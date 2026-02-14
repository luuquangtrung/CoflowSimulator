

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
    inputs.scenario_onoff = 'online'; 
    
    %======================================================
    % Generation of colfows and fabric
    %======================================================
    switch inputs.NETWORK_SOURCE
        case 'manual'
            [fabric, coflows] = utils.generateTraces(trace_type, inputs, n_machines, n_coflows); 
            
            %--------------------------------------------------------------
            % Save generated instance
            if params.export_network_as_text 
                config_name = strcat('on_', trace_type, ...
                    '_m', num2str(n_machines),'_c', num2str(n_coflows), ...
                    '_p', num2str(10*PRIO_PROBAS(2)), '_l', num2str(ARRIVAL_RATE));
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
        % INSERT CODE
    end % end if RUN_SIMULATIONS
    
end % end loop of iter

t2 = cputime;      % finish
t_total = t2 - t1; % computing time

fprintf('\n[%d,%d]\n', n_machines, n_coflows);
fprintf('t_total = %.5fs (%.5fh), n_iters = %d\n', t_total, t_total/3600, n_iters);



%% POST-PROCESSING

if params.RUN_SIMULATIONS
    
    % INSERT CODE
    
end % end if RUN_SIMULATIONS










