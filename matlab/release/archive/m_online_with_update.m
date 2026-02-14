% clc
% clear all;
% close all;

warning('off');

% Add CPLEX path
addpath('C:\Program Files\IBM\ILOG\CPLEX_Studio1210\cplex\matlab\x64_win64');

%=================================================================================
OptimIn.seed_id = in_seed_id;
rng(OptimIn.seed_id); % FIX THE RANDOMNESS
%=================================================================================


%% Initialization
% OptimIn.solver = 'cplexmilp';   % either 'cplexmilp' or 'intlinprog'
OptimIn.solver = 'intlinprog'; 

OptimIn.options = [];
if 	strcmp(OptimIn.solver, 'intlinprog') 
    OptimIn.options = optimoptions('intlinprog');
    OptimIn.options.Display = 'off';
    % OptimIn.options.MaxTime = 10;      % max compute time         
    % OptimIn.options.MaxNodes = 1e6;  % max compute nodes
end
fprintf("Using %s\n", OptimIn.solver);

OptimIn.showCoflowInfo = false; % display coflow information
OptimIn.showEpochInfo = true;  % display information in each epoch
OptimIn.showSummary = true;     % display information in each epoch
OptimIn.fixRandomness = true;   % fix the random seed 

%=================================================================================
% OptimIn.allowPreemption = true; % set true to allow preemption
OptimIn.allowPreemption = false;
%=================================================================================


%=================================================================================
% mod_names = {'heu_v2_min_link'; 'heu_v2_min_sum_negative'; 'heu_v2_min_sum_congested';
%              'sincronia'; 'cs_mha'; 'varys'};  
mod_names = {'heu_v2_min_link'; 'heu_v2_min_sum_negative'; 'heu_v2_min_sum_congested';
             'sincronia'; 'cs_mha'}; 
% mod_names = {'heu_v2_min_sum_negative'; 'sincronia'; 'cs_mha'}; 
% mod_names = {'heu_v2_min_sum_negative';'cs_mha'}; 
mod_names = {'heu_v2_min_sum_negative'}; 
% mod_names = {'sincronia'}; 
% mod_names = {'cs_mha'}; 
% mod_names = {'varys'}; 

n_methods = length(mod_names);        
OptimIn.n_methods = n_methods;
OptimIn.mod_names = mod_names;
OptimIn.n_slots = 500; % nb of time slots (for maxCdsRelax and maxCdsOptim)

% Additional options: 
%       runPredictCct: predict accept/reject based on CCT in bottleneck)
%       runAllocation: run allocation algorithm after having order
for mm = 1:n_methods
    mod_name = mod_names{mm};
    switch mod_name
        case {'heu_v1_min_link','heu_v1_min_sum_negative','heu_v1_min_sum_congested'...
              'heu_v2_min_link','heu_v2_min_sum_negative','heu_v2_min_sum_congested'}   
            OptimIn.mod_option.(mod_name).runPredictCct = true;
            OptimIn.mod_option.(mod_name).runAllocation = true;
        case {'sincronia','cs_mha'}
            OptimIn.mod_option.(mod_name).runPredictCct = false;
            OptimIn.mod_option.(mod_name).runAllocation = true;
        case {'varys','maxCdsRelax','maxCdsOptim',...
               'maxCdsFixSlotRelax','maxCdsFixSlotOptim'} 
            % varys and maxCds don't need Backtrack and Alloc
            OptimIn.mod_option.(mod_name).runPredictCct = false;
            OptimIn.mod_option.(mod_name).runAllocation = false;
    end
end


% % Generation of colfows and fabric
% [n_machines, n_all_coflows, Lambda] = deal(5, 10, 5);
% [original_fabric, original_coflows] = ResourceAllocationAlgos.Trung.online.onGenArchitecture(OptimIn, n_machines, n_all_coflows, Lambda);
% 
% arrival_times = [original_coflows.arrival];
% n_links    = original_fabric.numFabricPorts;    % nb of fabric ports (ingress+egress)    
% n_machines = n_links/2;                         % nb of machines on the fabric
% n_coflows  = length(original_coflows);          % nb of coflows
% n_flows    = [original_coflows.numFlows];       % nb of flows of each coflow
% n_flows_all = sum(n_flows);                     % total nb of flows
% 
% for c = original_coflows
%     c.addParam.is_processed = false;
%     c.addParam.status = "unprocessed";
% end
    
    
%=================================================================================
% RUN EACH ALGORITHM
%=================================================================================
Final = struct;
Final.variant = struct; %cell(1, n_methods);
t1 = cputime; % start

% Take input parameters from the wrapper
slot_duration   = in_slot_duration; % Delta = 0.1 for example
n_machines      = in_n_machines;
n_coflows       = in_n_coflows;
Lambda          = in_lambda;
max_n_flows     = in_max_n_flows;
generate_method = in_generate_method; % 'random';

OptimIn.slot_duration = slot_duration;
OptimIn.max_n_flows   = max_n_flows;

% Generation of colfows and fabric
% [n_machines, n_coflows, Lambda] = deal(1, 10, 5); %deal(10, 100, 5);
switch generate_method
    case 'random'
        [fabric, coflows] = ResourceAllocationAlgos.Trung.online.onGenArchitecture(OptimIn, n_machines, n_coflows, Lambda);
    case 'facebook'    
        [fabric, coflows] = ResourceAllocationAlgos.Trung.online.onFacebookData(OptimIn, n_machines, n_coflows, Lambda);
    case 'from_instance'
        load('+ResourceAllocationAlgos/+Trung/instances/on_20_1000_20.mat');     
end


for mm = 1:length(mod_names) 
    
    mod_name = mod_names{mm}; 
    
    arrival_times = [coflows.arrival];
    n_links    = fabric.numFabricPorts;	% nb of fabric ports (ingress+egress)    
    n_machines = n_links/2;        		% nb of machines on the fabric
    n_coflows  = length(coflows);       % nb of coflows
    n_flows    = [coflows.numFlows];    % nb of flows of each coflow
    n_flows_all = sum(n_flows);         % total nb of flows
    deadlines = [coflows.deadline];     % deadline of all coflows
    
    for c = coflows
        c.addParam.is_processed = false;
        c.addParam.status = "unprocessed";
    end
        
    %% Iterations    
    slot_max = ceil(max(arrival_times)/slot_duration); % max nb of slot to receive all coflows

    epoch = 1;       
    n_processed = 0; % cummulated nb of processed coflows
    n_responses = 0; % nb of responsed coflows (either accepted or rejected)

    S = {}; % set of arriving coflows in each epoch
    P = {}; % set of processing coflows in each epoch
	
	%=================================================================================
    % initially no link is occupied
    % OptimIn.t_release = zeros(1, n_links);
    %=================================================================================
	
    % start time
    t_mm_1 = cputime; 
	
	S_epoch_cum = []; % cummulative set of all arrivals

    while n_responses < n_coflows
%     for epoch = 1:8    
        
        % Current time slot
        current_slot = [slot_duration*(epoch-1), slot_duration*epoch];
		
		% Decision time of the next time slot
		next_decision_time = current_slot(2) + slot_duration;				

        % Set of arriving coflows in epoch: S_t
        S_id = find(arrival_times >= current_slot(1) & arrival_times < current_slot(2));
        S_epoch = coflows(S_id);
        for c = S_epoch
            c.addParam.is_processed = true;
            c.addParam.status = "pending";
        end
        S_epoch_cum = [S_epoch_cum, S_epoch]; % set of all arrival until this epoch

        n_processed = n_processed + length(S_epoch);
		
		%=================================================================================
		% Update coflow status: Finished 
		OptimIn.t_release = zeros(1, n_links);	
		finishes_epoch = [];  
        rejects = [];
        
        for c = S_epoch_cum %original_coflows
            % finished coflows in this epoch
            % if ~strcmp(c.addParam.status, "rejected") && c.departure >= current_slot(1) && c.departure <= current_slot(2)
			if ~strcmp(c.addParam.status, "rejected") && c.departure <= current_slot(1) && c.departure ~= -1
               c.addParam.status = "finished";
               finishes_epoch = [finishes_epoch, c.id];
            end

            % if the deadline of a coflow is passed -> rejected
            if ~strcmp(c.addParam.status, "finished") && current_slot(1) >= c.deadline
                c.addParam.status = "rejected";
                rejects = [rejects, c.id];
            end 
			
			% append t_release of SENDING and FINISHED coflows to release dates
			if strcmp(c.addParam.status, "sending") ||  strcmp(c.addParam.status, "finished")
				OptimIn.t_release = [OptimIn.t_release; c.addParam.t_release];
			end			
		end

		% Final release dates
		if size(OptimIn.t_release, 1) > 1
			OptimIn.t_release = max(OptimIn.t_release);
		end
		
			
        %=================================================================================
        % Set of processing coflows in this epoch: P_t = S_t + P_{t-1} (unfinished coflows)
        % "finished":     admitted and finished
        % "processing":   admitted, started but not yet finished
        % "pending":      admitted, not yet started
        % "rejected":     rejected after either DCoflow or greedy allocation

        P_epoch = S_epoch;   
        if epoch > 1
            for c = P{epoch-1}
				% append PENDING and WAITING coflows to P_epoch
				if strcmp(c.addParam.status, "pending") || strcmp(c.addParam.status, "waiting") 
					P_epoch(end+1) = c; 
				end
				% if preemption is allowed, SENDING coflows are also added to P_epoch
				if OptimIn.allowPreemption
					if strcmp(c.addParam.status, "sending")
						P_epoch(end+1) = c; 
					end
				end
            end
        end   
        P{epoch} = P_epoch; % save P{epoch}
        %=================================================================================

        P_epoch_n_coflows = length(P_epoch);    % nb of cflows in P_epoch
        P_deadlines = [P_epoch.deadline];       % deadlines of colfows in P_epoch
        P_coflows_ids = [P_epoch.id];           % id of coflows in P_epoch

        %=================================================================================
        % Epoch information (part 1)
        if OptimIn.showEpochInfo	
            fprintf('epoch %d [%.2f, %.2f]:\n', epoch, current_slot(1), current_slot(2));
			fprintf(['\t t_release = [' repmat('%.4f,', 1, numel(OptimIn.t_release)) ']\n'], OptimIn.t_release);
            % fprintf('\t sending:\n');
            % for c = S_epoch_cum
                % if strcmp(c.addParam.status, "sending")
                    % fprintf(['\t\t c%d initially has: [' repmat('%.4f,', 1, numel(c.flows.volume_initial)) '], '], c.id, c.flows.volume_initial);
                    % fprintf(['now remains: [' repmat('%.4f,', 1, numel(c.flows.volume)) ']\n'], c.flows.volume);
                % end
            % end

            fprintf(['\t arrivals = [' repmat('%d,',1,numel(S_epoch)) '],'], [S_epoch.id]);
            fprintf([' served = [' repmat('%d,',1,numel(P_epoch)) ']\n'], [P_epoch.id]);
        end
		if OptimIn.showEpochInfo
			P_epoch_status = {};
			for ii = 1:length(P_epoch)
				P_epoch_status{end+1} = P_epoch(ii).addParam.status;
			end
		
            fprintf("\t end_epoch_status = ["); fprintf("'%s', ", P_epoch_status{:}); fprintf("]\n")
            fprintf(['\t finished = [' repmat('%d,', 1, numel(finishes_epoch)) ']\n'], finishes_epoch);
			% fprintf('\t sending:\n');
			% for c = S_epoch_cum
                % if strcmp(c.addParam.status, "sending")
                    % fprintf(['\t\t c%d initially has: [' repmat('%.4f,', 1, numel(c.flows.volume_initial)) '], '], c.id, c.flows.volume_initial);
                    % fprintf(['now remains: [' repmat('%.4f,', 1, numel(c.flows.volume)) ']\n'], c.flows.volume);
                % end
			% end
        end
		
        %=================================================================================
        % Run   
		n_sending = 0; % nb of SENDING coflows at the end of this epoch
		
        if ~isempty(P_epoch) %&& length(P_epoch) > 1

            switch mod_name
                % Proposed heuritics - DCoflow
                case {'heu_v1_min_link','heu_v1_min_sum_negative','heu_v1_min_sum_congested'...
                      'heu_v2_min_link','heu_v2_min_sum_negative','heu_v2_min_sum_congested'}   
                    OptimIn.heu_version = mod_name(1:6);        % choice of heuristic version: 'heu_v1'/'heu_v2'
                    OptimIn.heu_xstar_choice = mod_name(8:end); % choice of xstar: 'min_link'/'min_sum_negative'/'min_sum_congested'
                    out{mm} = ResourceAllocationAlgos.Trung.online.fon_dcoflow(OptimIn, fabric, P_epoch, current_slot);
                    out{mm}.ini_order = out{mm}.order;
                    out{mm}.method = mod_name; % save method name

                % Sincronia [Agarwal2018]: Ordering
                case 'sincronia'
                    out{mm}.ini_order = ResourceAllocationAlgos.Trung.online.fon_sincronia(fabric, P_epoch);
                    out{mm}.order = out{mm}.ini_order;
                    out{mm}.method = mod_name; % save method name
                    
                % CS-MHA [Luo2016]: Ordering
                case 'cs_mha'    
                    out{mm} = ResourceAllocationAlgos.Trung.online.fon_cs_mha(fabric, P_epoch, current_slot);
                    out{mm}.ini_order = out{mm}.order;
                    out{mm}.method = mod_name; % save method name

                % Varys [Chowdhury2014]: Ordering + Allocation
                case 'varys'   
                    temp = ResourceAllocationAlgos.Trung.online.fon_varys(fabric, P_epoch);    
                    temp.zn  = (temp.cct <= P_deadlines); % temp.cct contains CCTs of all coflows
                    temp.ccts = temp.cct(temp.zn); 
                    temp.nac = sum(temp.zn);
                    temp.rejects = find(temp.zn < 0.1); % for safety
                    temp.accepts = find(temp.zn > 0.9); % for safety
                    temp.method = 'varys';
                    out{mm} = temp;
            end

            %=================================================================================
            % REMOVE LATE COFLOWS FROM THE ORDER (only applies for DCoflow)
            %=================================================================================
            if OptimIn.mod_option.(mod_name).runPredictCct 

                % Initial guess, with only CCTs, without backtracking
                out{mm}.ini_ccts = ...
                    ResourceAllocationAlgos.Trung.online.onEvalCctFromOrder(fabric, P_epoch, out{mm}.order); 
                out{mm}.ini_zn = (out{mm}.ini_ccts <= P_deadlines);
                out{mm}.ini_nac = sum(out{mm}.ini_zn);
                out{mm}.ini_order_star = find(out{mm}.ini_ccts > P_deadlines); % sigma^star: coflows that do not meet their deadlines

                out{mm}.pred_ccts = out{mm}.ini_ccts;			% predicted CCTS (without running alloc algo)
                out{mm}.order_star = out{mm}.ini_order_star;

                % Backtrack to remove rejected coflows from the order
                while ~isempty(out{mm}.order_star)
                    kstar = out{mm}.order_star(1);              % first coflow in sigma^star
                    kstar_id = find(out{mm}.order == kstar);    % id of k^star in sigma

                    % Calculate the CCT of sigma(k^star)
                    temp = ResourceAllocationAlgos.Trung.online.onEvalCctFromOrder(fabric, P_epoch, out{mm}.order(1:kstar_id));
                    kstar_cct = temp(kstar); % note: the order in temp is 1:n_coflows
                    kstar_deadline = P_epoch(kstar).deadline;

                    if kstar_cct > kstar_deadline
                        % Remove k^star from sigma
                        out{mm}.order(kstar_id) = []; 
                    end
                    % Remove k^star from sigma^star
                    out{mm}.order_star(1) = []; 
                end
                % Update ccts (set CCT of retard coflows to 0)
                out{mm}.pred_rejects = setdiff(out{mm}.ini_order, out{mm}.order);	% predicted rejected coflows
                out{mm}.pred_ccts(out{mm}.pred_rejects) = 0; 

                % Final predicted results
                out{mm}.pred_zn = ones(1, P_epoch_n_coflows); 
                out{mm}.pred_zn(out{mm}.pred_rejects) = 0;
                out{mm}.pred_accepts = sort(out{mm}.order);
                out{mm}.pred_nac = length(out{mm}.order);

                % Reset status of REJECTED coflows (the k_star)
                for ii = out{mm}.pred_rejects
                    P_epoch(ii).addParam.status = "rejected";
                end
            end 

            %=================================================================================
            % GREEDY ALLOCATION
            %=================================================================================    
            if OptimIn.mod_option.(mod_name).runAllocation
                
  
                % Run greedy
                greedy_out_epoch = ResourceAllocationAlgos.Trung.online.onGreedyWithReleaseDate(...
                                            OptimIn, fabric, P_epoch, out{mm}.order, current_slot);
                                        
                greedy_out{epoch} = greedy_out_epoch; % save greedy solution in each epoch

				% Reset release dates of all links
				% OptimIn.t_release = zeros(1, n_links);

                %---------------------------------------------------------------------------------
                if greedy_out_epoch.alloc_success

                    out{mm}.zn      = greedy_out_epoch.zn;
                    out{mm}.ccts    = greedy_out_epoch.ccts;
                    out{mm}.nac     = greedy_out_epoch.nac;
                    out{mm}.rejects = greedy_out_epoch.rejects; 
                    out{mm}.accepts = greedy_out_epoch.accepts; 

                    %---------------------------------------------------------------------------------
                    % Update status of all coflows after success allocation for the next time slot
                    %---------------------------------------------------------------------------------
                    % REJECTED
                    for ii = out{mm}.rejects
                        P_epoch(ii).addParam.status = "rejected";
                    end
                    
					% OptimIn.t_release = zeros(1, n_links);
					
                    for ii = out{mm}.accepts
                        c = P_epoch(ii);

						%------------------------------------------
						% FINISHED: c finishes before the end of the next slot
                        if c.addParam.c_t_end <= next_decision_time % c_proc_end(ii) <= current_slot(2) 
                            c.addParam.status = "finished";
							
							% departure time: need to account for current_slot(1)
                            c.departure = c.addParam.c_t_end; 
							
							% append t_release of coflow c to release dates
							% OptimIn.t_release = [OptimIn.t_release; c.addParam.t_release];
							
						%------------------------------------------
						% PENDING: c starts after the end of the next slot 
                        elseif c.addParam.c_t_start >= next_decision_time % c_proc_start(ii) >= current_slot(2)    
                            c.addParam.status = "pending";
							
						%------------------------------------------	
						% SENDING: c starts before and finishes after end_of_next_slot
                        elseif c.addParam.c_t_start <= next_decision_time && c.addParam.c_t_end > next_decision_time
                          
							c.addParam.status = "sending";
                            
                            n_sending = n_sending + 1;
							
							% departure time: need to account for current_slot(1)
                            c.departure = c.addParam.c_t_end;
							
							% % append t_release of coflow c to release dates
							% OptimIn.t_release = [OptimIn.t_release; c.addParam.t_release];

                        end % end if c_proc_end

                    end % end loop through accepted coflows
					
					% % Final release dates
					% if size(OptimIn.t_release, 1) > 1
						% OptimIn.t_release = max(t_release);
					% end
					
					% % if preemption is allowed, all links are liberated at the beginning of each slot
					% if OptimIn.allowPreemption
						% OptimIn.t_release = zeros(1, n_links);
					% end
					% fprintf(['\t t_release = [' repmat('%.4f,', 1, numel(OptimIn.t_release)) '],'], OptimIn.t_release);
                %---------------------------------------------------------------------------------    
                else % unsuccessful allocation for all coflows due to the unavailability of fabric links

                    out{mm}.zn      = zeros(1, P_epoch_n_coflows);
                    out{mm}.ccts    = zeros(1, P_epoch_n_coflows);
                    out{mm}.nac     = 0;
                    out{mm}.rejects = []; %1:P_epoch_n_coflows; %[P_epoch.id]; 
                    out{mm}.accepts = []; 

                    % Update status of all coflows in P_epoch to "waiting"
                    for c = P_epoch
                        c.addParam.status = "waiting";
                    end
                end % end if alloc_success

            end % end if runAllocation
            
			%=================================================================================
			% Summary of accepts/rejects/finishes in this epoch  			
			%=================================================================================				   
			accepts_epoch = P_coflows_ids(out{mm}.accepts); % real ids of accepted coflows in this epoch
			rejects_epoch = P_coflows_ids(out{mm}.rejects); % real ids of accepted coflows in this epoch
			
            if OptimIn.showEpochInfo
                fprintf(['\t accepts = [' repmat('%d,', 1, numel(accepts_epoch)) '],'], accepts_epoch);
                fprintf([' rejects = [' repmat('%d,', 1, numel(rejects_epoch)) ']\n'], rejects_epoch);
            end
            
			Final.variant.(mod_name).out{epoch} = out{mm};		
			Final.variant.(mod_name).accepts_epoch{epoch} = accepts_epoch;
			Final.variant.(mod_name).rejects_epoch{epoch} = rejects_epoch;
			
			% n_accepts and r_accepts
			% Final.variant.(mod_name).nac(epoch) = length(accepts_epoch);
			% Final.variant.(mod_name).rac(epoch) = length(accepts_epoch)/P_epoch_n_coflows;

			% cct per accepted coflow
			% Final.variant.(mod_name).cct(epoch) = sum(out{mm}.ccts)/out{mm}.nac;

			% Prediction error of other methods than sincronia/maxCdsOptim/maxCdsRelax
			% if OptimIn.mod_option.(mod_name).runPredictCct  
			% 	Final.variant.(mod_name).pred_err(epoch) = (out{mm}.pred_nac - out{mm}.nac)/(out{mm}.pred_nac); 
			% end
			%=================================================================================
		else 
			% if P_epoch is empty
			out{mm} = {};

        end % end if ~isempty(P_epoch)
		
		%=================================================================================
        % UPDATE OF COFLOW STATUS AND REMAINING VOLUME AT NEXT_DECISION_TIME
		%=================================================================================
        n_responses = 0;
        % finishes_epoch = [];  
        for c = S_epoch_cum %original_coflows
            % % finished coflows in this epoch
            % if ~strcmp(c.addParam.status, "rejected") && ...
                    % c.departure >= current_slot(1) && c.departure <= current_slot(2)
               % c.addParam.status = "finished";
               % finishes_epoch = [finishes_epoch, c.id];
            % end

            % % if the deadline of a coflow is passed -> rejected
            % if ~strcmp(c.addParam.status, "finished") && current_slot(1) >= c.deadline
                % c.addParam.status = "rejected";
                % % rejects = [rejects, c.id];
            % end 

            % nb of responsed coflows (either accepted or rejected)
            if strcmp(c.addParam.status, "finished") || strcmp(c.addParam.status, "rejected")
                n_responses = n_responses + 1; 
            end
			
			% update remaining volume of SENDING coflows at next_decision_time
			% if true %OptimIn.allowPreemption
			if strcmp(c.addParam.status, "sending")
                %fprintf("c%d is sending\n", c.id);
				for f = c.flows
					f_start = c.addParam.f_t_start(f.id);
                    f_end = c.addParam.f_t_end(f.id);
                    % fprintf("\t\t f%d%d: f_start = %.4f, t_dec = %.4f\n", c.id, f.id, f_start, next_decision_time);
					if f_start < next_decision_time % flow f starts before next_decision_time 
						f_time_passed = min(next_decision_time, f_end) - f_start; % 'min' in case f finishes in the middle of a slot
                        
						% remaining volume (note: f_rates is always 1 with greedy allocation)
                        if OptimIn.allowPreemption
                            f.volume = f.volume - 1*f_time_passed;
                        else
                            f.volume = f.volume_initial - 1*f_time_passed;
                        end
					end
				end
			end
							
        end
		%=================================================================================
		
        if OptimIn.showEpochInfo
			P_epoch_status = {};
			for ii = 1:length(P_epoch)
				P_epoch_status{end+1} = P_epoch(ii).addParam.status;
			end
		
            fprintf("\t end_epoch_status = ["); fprintf("'%s', ", P_epoch_status{:}); fprintf("]\n")
            fprintf(['\t finished = [' repmat('%d,', 1, numel(finishes_epoch)) ']\n'], finishes_epoch);
			fprintf('\t sending:\n');
			for c = S_epoch_cum
                if strcmp(c.addParam.status, "sending")
                    fprintf(['\t\t c%d initially has: [' repmat('%.4f,', 1, numel(c.flows.volume_initial)) '], '], c.id, c.flows.volume_initial);
                    fprintf(['now remains: [' repmat('%.4f,', 1, numel(c.flows.volume)) ']\n'], c.flows.volume);
                end
			end
        end
               
        % Save finishes_epoch to Final struct
        Final.variant.(mod_name).finishes_epoch{epoch} = finishes_epoch;
    
		%=================================================================================
		epoch = epoch + 1;	
    
    end % end loop (while) of epoch
	
	t_mm_2 = cputime; % end time
    
	%=================================================================================
    % Summarized results of all epoches   
	%=================================================================================
    Final.variant.(mod_name).time = t_mm_2 - t_mm_1; % computing time of method 'mm'
    
    finishes = [];  % set of total finished coflows
    rejects = [];   % set of total rejected coflows
    
    for c = S_epoch_cum %original_coflows
        % finished coflows
        if strcmp(c.addParam.status, "finished")
            finishes = [finishes, c.id];
        end
        % rejected coflows
        if strcmp(c.addParam.status, "rejected")
            rejects = [rejects, c.id];
        end
    end
          
	Final.variant.(mod_name).finishes = finishes;
	Final.variant.(mod_name).rejects = rejects;
	
	Final.variant.(mod_name).nac = numel(finishes);
	Final.variant.(mod_name).rac = round(numel(finishes)/n_coflows, 4);
    
    % ccts
    tmp = zeros(1, n_coflows);
    for ci = Final.variant.(mod_name).finishes
        tmp(ci) = coflows(ci).departure - coflows(ci).arrival;     
    end
    Final.variant.(mod_name).ccts = tmp;
	
    if OptimIn.showSummary 
        fprintf('Summary of %s\n', mod_name);
        fprintf('\t slot_duration = %.2f, rate = %.4f\n', slot_duration, Final.variant.(mod_name).rac);
        fprintf(['\t %d finishes = [' repmat('%d,', 1, numel(finishes)) ']\n'], numel(finishes), finishes);
        fprintf(['\t %d rejects = [' repmat('%d,', 1, numel(rejects)) ']\n'], numel(rejects), rejects);
    end
	%=================================================================================
    % Detailed coflow table
	%=================================================================================
	% c.id c.numFlows c.addParam.CCT0 c.addParam.cct_norm_avg
	if OptimIn.buildCoflowTable
		cotable.(mod_name).cid     = [coflows.id]';  
		cotable.(mod_name).n_flows = [coflows.numFlows]'; 
		tmp1 = zeros(n_coflows, 1);
		tmp2 = zeros(n_coflows, 1);
		for c = coflows
			tmp1(c.id) = c.addParam.CCT0; 
			if isfield(c.addParam, 'cct_norm_avg')
				tmp2(c.id) = c.addParam.cct_norm_avg;
			end
		end
		cotable.(mod_name).CCT0         = tmp1; 
		cotable.(mod_name).cct_norm_avg = tmp2;
		clearvars tmp1 tmp2;
	end
    % Reset coflows (needed in with_update version)
    % ResourceAllocationAlgos.Trung.online.onResetArchitecture(original_fabric, original_coflows);
 

end % end loop of mm

clearvars i ii iii kstar kstar_cct kstar_deadline kstar_id lnk mm 
t2 = cputime;      % finish
t_total = t2 - t1; % computing time


% all_arrivals = [original_coflows.arrival]
% all_departures = [original_coflows.departure]
% all_deadlines = [original_coflows.deadline]

Final.nac = zeros(n_methods, 1);
Final.rac = zeros(n_methods, 1);
Final.cct_avg = zeros(n_methods, 1);
Final.time = zeros(n_methods, 1);

for mm = 1:n_methods
    mod_name = mod_names{mm}; 
    Final.nac(mm) = Final.variant.(mod_name).nac;
	Final.rac(mm) = Final.variant.(mod_name).rac;
    Final.cct_avg(mm) = round(sum(Final.variant.(mod_name).ccts)/Final.nac(mm), 4);
	Final.time(mm) = Final.variant.(mod_name).time;
end

T_final = table(mod_names, Final.nac, Final.rac, Final.cct_avg, Final.time); 
T_final.Properties.VariableNames = {'method','nac','rac','cct_avg','time'};
% writetable(T_final, strcat(base_path, '/results/temp.txt'), 'Delimiter', ' ') 


if OptimIn.allowPreemption 
    fprintf("---------------\npreemption\n---------------\n"); 
else
    fprintf("---------------\nnon-preemption\n---------------\n");
end
fprintf("Total time = %.3f minutes\n", t_total/60);
T_final











