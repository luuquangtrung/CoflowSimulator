

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
if params.fix_randomness
    rng(params.seed_id); % disp('FIX THE RANDOMNESS')
end
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%


%% INITIALIZATION

inputs.options = [];
if 	strcmp(params.solver, 'intlinprog') 
    inputs.options = optimoptions('intlinprog');
    inputs.options.Display = 'off';
    % inputs.options.MaxTime = 10;    % max compute time         
    % inputs.options.MaxNodes = 1e6;  % max compute nodes
end

n_methods = length(mod_names);        
inputs.n_methods = n_methods;
inputs.mod_names = mod_names;


t1 = cputime; % start

for iter = 1:n_iters 
    fprintf('%d-', iter);
    if mod(iter, 50) == 0; fprintf('\n'); end
    if n_iters < 50 && iter == n_iters; fprintf('\n'); end
    
    inputs.iter = iter;
    inputs.scenario_onoff = 'offline'; 
    
    %======================================================
    % Generation of colfows and fabric
    %======================================================
    switch inputs.NETWORK_SOURCE
        case 'manual'
            [fabric, coflows] = utils.generateTraces(trace_type, inputs, n_machines, n_coflows); 
            
            %--------------------------------------------------------------
            % Save generated instance
            if params.export_network_as_text 
                config_name = strcat('off_', trace_type, ...
                    '_m', num2str(n_machines),'_c', num2str(n_coflows), '_p', num2str(10*PRIO_PROBAS(2)));
                if length(unique(inputs.PRIO_WEIGHTS)) > 1 % coflows have weights
                    config_name = strcat('w_', config_name);
                end  
                dir_path = strcat(params.base_path, params.instance_path, config_name);
                fname = strcat(dir_path, '/', config_name, '_in', num2str(iter, '%03d'), '.txt');

                % Create folder
                if ~exist(dir_path, 'dir'); mkdir(dir_path); end
                % Export
                utils.fromTracesToText(trace_type, fabric, coflows, fname);
            end 
            %--------------------------------------------------------------
            
        case 'from_local_file'
            [fabric, coflows] = utils.fromTextToTraces(inputs.local_file_path);
            
            % get type of network 
            fid = fopen(inputs.local_file_path, 'r');
            trace_type = fscanf(fid, '%s', [1,1]);
            fclose(fid);
            
        case 'from_local_folder'
            % take the iter-th file in the local folder
            iter_file = inputs.local_folder_filenames(iter).name; 
            iter_file_path = strcat(inputs.local_folder_path, iter_file);
            
            % generate trace from iter_file
            [fabric, coflows] = utils.fromTextToTraces(iter_file_path);
            
            % get type of network 
            fid = fopen(iter_file_path, 'r');
            trace_type = fscanf(fid, '%s', [1,1]);
            fclose(fid);
    end
    %======================================================
    
    % Take parameters from fabric and coflows object
    n_links    = fabric.numFabricPorts;     % nb of fabric ports (ingress+egress) 
    n_machines = n_links/2;                 % nb of machines
    n_coflows  = length(coflows);           % nb of coflows
    n_flows    = [coflows.numFlows];        % nb of flows of each coflow
    n_flows_all = sum(n_flows);             % total nb of flows
    deadlines = [coflows.deadline];         % deadline of all coflows

    %======================================================
    % RUN SIMULATIONS
    %======================================================
    if params.RUN_SIMULATIONS

        mod_names = inputs.mod_names;

        for mm = 1:length(mod_names)

            mod_name = mod_names{mm}; 
            inputs.mod_name = mod_name;

            % fprintf('%s\n', mod_name);
            t_mm_1 = cputime; % start time

            %=================================================================================
            % RUN SCHEDULING ALGORITHMS
            %=================================================================================
            switch mod_name

                % Optimization from [Tseng2019]: CDS-LP (binary zn), CDS-LPA (continuous zn), direct allocation 
                case {'CdsOptim','CdsRelax','w_CdsOptim','w_CdsRelax'} 
                    temp =  ResourceAllocationAlgos.optimization...
                            .optim_cds(inputs, fabric, coflows, mod_name); 
                    temp.method = mod_name;
                    out{mm} = temp;
                    clearvars tseng_options;

                % CS-MHA [Luo2016]: Ordering
                case {'cs_mha', 'cs_dp'}    
                    out{mm} = CoflowOrderAlgos.DeadlineAwareAlgos...
                              .csmha(mod_name, fabric, coflows);
                    out{mm}.ini_order = out{mm}.order;
                    out{mm}.method = mod_name; % save method name

                % DCoflow: all variants
                case {'dcoflow_min_all','dcoflow_min_negative','dcoflow_min_congested',...
                      'w_dcoflow_min_all','w_dcoflow_min_negative','w_dcoflow_min_congested',...
                      'dcoflow_dp','dcoflow_mh'}  
                    out{mm} = CoflowOrderAlgos.DeadlineAwareAlgos...
                              .dcoflow(mod_name, fabric, coflows);
                % DCoflow-BR
                case {'dcoflow_br'}          
                    out{mm} = CoflowOrderAlgos.DeadlineAwareAlgos...
                              .dcoflow_br(fabric, coflows);

                % Sincronia [Agarwal2018]: Ordering
                case 'sincronia'
                    out{mm}.ini_order = CoflowOrderAlgos.WeightBasedAlgos...
                                        .sincronia_BSSI(fabric, coflows);
                    out{mm}.order = out{mm}.ini_order;
                    out{mm}.method = mod_name; % save method name

                % Varys [Chowdhury2014]: Ordering + Allocation
                case 'varys'   
                    temp = ResourceAllocationAlgos.varys...
                           .varys_offline(fabric, coflows);    
                    temp.zn  = (temp.cct <= deadlines); % temp.cct contains CCTs of all coflows
                    temp.ccts = temp.cct(temp.zn); 
                    temp.nac = sum(temp.zn);
                    temp.rejects = find(temp.zn < 0.1); % for safety
                    temp.accepts = find(temp.zn > 0.9); % for safety
                    temp.method = 'varys';
                    out{mm} = temp;

            end

            % Elapsed time for scheduling
            if inputs.mod_option.(mod_name).runAllocation 
                out{mm}.t_sch = cputime - t_mm_1; 
            else
                out{mm}.t_sch = 0;
            end

            %=================================================================================
            % RUN GREEDY ALLOCATION
            %=================================================================================
            if inputs.mod_option.(mod_name).runAllocation
                greedy_out = ResourceAllocationAlgos.greedyAllocation...
                             .greedyFlowScheduling(fabric, coflows, out{mm}.order);

                greedy_out_ccts = greedy_out.ccts(out{mm}.ini_order);
                tmp = greedy_out_ccts;
                tmp(tmp == 0) = inf;

                out{mm}.zn                = (tmp <= deadlines(out{mm}.ini_order)); % attention: ccts contains only cct of accepted coflows
                out{mm}.accepts           = out{mm}.ini_order(out{mm}.zn); 
                out{mm}.rejects           = out{mm}.ini_order(~out{mm}.zn);
                out{mm}.ccts_after_greedy = greedy_out_ccts;
                out{mm}.ccts              = greedy_out_ccts(out{mm}.zn); % greedy_out.ccts
                out{mm}.nac               = sum(out{mm}.zn);

            end

            %=================================================================================
            % Update status of each coflow
            %=================================================================================
            for ii = out{mm}.accepts
                coflows(ii).addParam.status = 'accepted';
            end
            for ii = out{mm}.rejects
                coflows(ii).addParam.status = 'rejected';
            end

            %=================================================================================
            % Normalized CCT of accepted coflows (divided by CCT0)
            %=================================================================================     
            tmp = zeros(1, n_coflows);
            for ii = 1:out{mm}.nac % out{mm}.accepts
                ci = out{mm}.accepts(ii);
                c = coflows(ci);
                % cct and normalized cct of coflow c
                c.addParam.cct 		= out{mm}.ccts(ii);
                c.addParam.cct_norm = round(c.addParam.cct/c.i_CCT_initial, 4);
                tmp(ii) = c.addParam.cct_norm;  
            end

            out{mm}.cct_norm_vec = tmp; % vector of normalized ccts

            % average cct and normalized cct of accepted coflows
            out{mm}.cct = sum(out{mm}.ccts)/out{mm}.nac;
            out{mm}.cct_norm = sum(out{mm}.cct_norm_vec)/out{mm}.nac; 

            % elapsed time
            t_mm_2 = cputime;       % end time
            t_mm = t_mm_2 - t_mm_1; % computing time of method 'mm'
            out{mm}.time = t_mm;

        end % end loop of mm

        %======================================================
        % SUMMARIZED RESULTS
        %======================================================
        for mm = 1:n_methods
            t_mm_1 = cputime; %clock; % start 
            mod_name = mod_names{mm};
            Final.variant.(mod_name).out{iter} = out{mm};

            % n_accepts and r_accepts
            Final.variant.(mod_name).nac(iter) = out{mm}.nac;
            Final.variant.(mod_name).rac(iter) = out{mm}.nac/n_coflows;

            % weighted acceptance rate
            wrac = 0;
            for ii = 1:out{mm}.nac % out{mm}.accepts
                ci = out{mm}.accepts(ii);
                c = coflows(ci);
                % cct and normalized cct of coflow c
                wrac = wrac + c.weight;
            end
            wrac = wrac/sum([coflows.weight]);
            Final.variant.(mod_name).wrac(iter) = wrac;
            clearvars wrac

            % average cct and average normalized cct (per accepted coflow)
            Final.variant.(mod_name).cct(iter) 		= out{mm}.cct;
            Final.variant.(mod_name).cct_norm(iter) = out{mm}.cct_norm;

            % prediction error of other methods than sincronia/maxCdsOptim/maxCdsRelax
            if inputs.mod_option.(mod_name).runPredictCct  
                Final.variant.(mod_name).pred_err(iter) = (out{mm}.pred_nac - out{mm}.nac)/(out{mm}.pred_nac); 
            end

            % time
            Final.variant.(mod_name).t_sch(iter) = out{mm}.t_sch; % time consumed for scheduling
            Final.variant.(mod_name).time(iter) = out{mm}.time;   % computing time of mm   

            %======================================================
            % Export file for result comparison
            %======================================================
            if params.export_comparison_results                   
                instance_name = strcat('off_', trace_type, '_m', num2str(n_machines), '_c', num2str(n_coflows), '_in', num2str(iter, '%03d'));
                utils.exportComparisonResults(iter, Final.variant.(mod_name), instance_name, 'trung.txt')
            end  % end olivier file
            %======================================================

        end % end loop of mm
    
    end
    
end % end loop of iter

t2 = cputime;      % finish
t_total = t2 - t1; % computing time

fprintf('\n[%d,%d]\n', n_machines, n_coflows);
fprintf('t_total = %.5fs (%.5fh), n_iters = %d\n', t_total, t_total/3600, n_iters);



%% POST-PROCESSING

if params.RUN_SIMULATIONS
    Final = utils.post_processing(inputs, mod_names, n_iters, Final);
    
    % Summarized table
    if params.build_recap_table 
        Final.mod_names = mod_names;
        preci = 4; % rounding results up to a certain number
        config_name = strcat('m',num2str(n_machines), '_c', num2str(n_coflows));
        
        if inputs.change_table_name
            T_final_name = inputs.new_table_name;
        else
            if strcmp(trace_type, 'synthetic')
                T_final_name = strcat('off_', num2str(n_iters), '_T_final_', trace_type, '_', config_name, '.txt');
            elseif strcmp(trace_type, 'facebook')
                T_final_name = strcat('off_', num2str(n_iters), '_T_final_', trace_type, '_', config_name, ...
                                      '_f', num2str(inputs.FLOW_RANGE(2)), '.txt');
            end
        end
        
        % Save T_final to text file
        T_final = utils.buildRecapTable(Final, preci);

        if params.export_recap_table
            writetable(T_final, strcat(params.base_path, params.table_path, T_final_name), 'Delimiter', ' ');
        end

        disp(T_final);

        % Debug
        if params.debug_mode
            fid = fopen(params.debug_path, 'a+');
            fprintf(fid, '\n[%d,%d]\n', n_machines, n_coflows);
            fprintf(fid, 't_total = %.5fs (%.5fh), n_iters = %d\n', t_total, t_total/3600, n_iters);
            fprintf(fid, 'method\trac_avg\twrac_avg\tcct_norm_avg\n');
            for i = 1:length(mod_names)
               fprintf(fid, '%s\t%.2f\t%.2f\t%.2f\n', T_final.method{i}, T_final.rac_avg(i), T_final.wrac_avg(i), T_final.cct_norm_avg(i)); 
            end
            %fclose(fid);
            fclose('all');
        end

    end
end










