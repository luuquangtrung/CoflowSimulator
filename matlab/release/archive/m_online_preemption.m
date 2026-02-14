% clc
% clear all;
% close all;

warning('off');

% Add CPLEX path
% addpath('C:\Program Files\IBM\ILOG\CPLEX_Studio1210\cplex\matlab\x64_win64');

%=================================================================================
if OptimIn.fixRandomness
    rng(OptimIn.seed_id); % FIX THE RANDOMNESS
end
%=================================================================================


%% Initialization
% OptimIn.solver = 'cplexmilp';   % either 'cplexmilp' or 'intlinprog'
OptimIn.solver = 'intlinprog'; 

OptimIn.options = [];
if 	strcmp(OptimIn.solver, 'intlinprog') 
    OptimIn.options = optimoptions('intlinprog');
    OptimIn.options.Display = 'off'; % 'off'/'final'/'iter'
    % OptimIn.options.MaxTime = 10;      % max compute time         
    % OptimIn.options.MaxNodes = 1e6;  % max compute nodes
end
fprintf("* using %s\n", OptimIn.solver);


%=================================================================================
% printOutput          
if OptimIn.printOutput
    fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
    fprintf(fid, "\tLP solver: %s\n", OptimIn.solver);
end
%=================================================================================


%=================================================================================
OptimIn.allowPreemption = true; % set true to allow preemption
% OptimIn.allowPreemption = false;
%=================================================================================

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
    
% Structure to save all results    
Final = struct;
Final.variant = struct; %cell(1, n_methods);
t1 = cputime; % start

% Take input parameters from the wrapper
slot_duration   = in_slot_duration; % Delta = 0.1 for example
n_machines      = in_n_machines;
n_arrivals      = in_n_arrivals;
Lambda          = in_lambda;
max_n_flows     = in_max_n_flows;
generate_method = in_generate_method; % 'random';

OptimIn.slot_duration = slot_duration;
OptimIn.max_n_flows   = max_n_flows;

% Generation of colfows and fabric
% [n_machines, n_coflows, Lambda] = deal(1, 10, 5); %deal(10, 100, 5);
switch generate_method
    case 'random'
        outputs = ResourceAllocationAlgos.Trung.online.onGenArchitecture(OptimIn, n_machines, n_arrivals, Lambda);
    case 'facebook'    
        outputs = ResourceAllocationAlgos.Trung.online.onFacebookData(OptimIn, n_machines, n_arrivals, Lambda);
    case 'from_instance'
        load('+ResourceAllocationAlgos/+Trung/instances/on_20_1000_20.mat');     
end

% for c = coflows; fprintf('c%d:', c.id); disp([c.flows.volume]); end;
if strcmp(generate_method, 'random') || strcmp(generate_method, 'facebook')
    coflows = outputs.coflows;
    fabric = outputs.fabric;
    n_coflows_per_arrival = outputs.n_coflows_per_arrival;
end

% initialize vector of start and end times in each epoch of each coflow
for c = coflows
	c.addParam.vec_t_start = [];
	c.addParam.vec_t_end   = [];
end

%=================================================================================
% RUN EACH ALGORITHM
%=================================================================================

for mm = 1:length(mod_names) 
    
    mod_name = mod_names{mm}; 
    
    
    %=================================================================================
    % printOutput          
    if OptimIn.printOutput
        fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
        fprintf(fid, "METHOD: %s\n", mod_name);
        fclose(fid);
    end
    %=================================================================================
    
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

    S = {};         % set of arriving coflows in each epoch
    P = {};         % set of processing coflows in each epoch
	
	%=================================================================================
    % initially no link is occupied
    OptimIn.t_release = zeros(1, n_links);
    %=================================================================================
	
    % start time
    t_mm_1 = cputime; 
	
	S_epoch_cum = []; % cummulative set of all arrivals

    
    %=================================================================================
    % printOutput          
    if OptimIn.printOutput
        fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
        fprintf(fid, "EPOCH INFORMATION:\n");
        fclose(fid);
    end
    %=================================================================================
    
    
    while n_responses < n_coflows
% 	for epoch = 1:8    
        
        % Current time slot
        current_slot = [slot_duration*(epoch-1), slot_duration*epoch];
		
		% Decision time of the next time slot
		% end_of_next_slot = current_slot(2) + slot_duration;				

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
            % fprintf(['\t t_release = [' repmat('%.4f,', 1, numel(OptimIn.t_release)) ']\n'], OptimIn.t_release);
            % fprintf(['\t arrivals = [' repmat('%d,',1,numel(S_epoch)) '],'], [S_epoch.id]);
            % fprintf([' served = [' repmat('%d,',1,numel(P_epoch)) ']\n'], [P_epoch.id]);
            % fprintf(fid, strcat('\t t_release = [', strjoin(string(OptimIn.t_release),  ', '), ']\n'));
            fprintf(strcat('\tarrivals = [', strjoin(string([S_epoch.id]),       ', '), '],'));
            fprintf(strcat(' t_arrival = [',  strjoin(string([S_epoch.arrival]),  ', '), '],'));
            fprintf(strcat(' served = [',   strjoin(string([P_epoch.id]),       ', '), ']\n'));
        end
        %=================================================================================
        
        
        %=================================================================================
        % printOutput          
        if OptimIn.printOutput
            fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');     
            fprintf(fid, '\t--------------------------------------------------------------------\n');
            fprintf(fid, '\tEPOCH %d [%.2f, %.2f]:\t', epoch, current_slot(1), current_slot(2));    
            %fprintf(fid, strcat('\t t_release = [', strjoin(string(OptimIn.t_release),  ', '), ']\n'));
            fprintf(fid, strcat(' arrivals = [', strjoin(string([S_epoch.id]),       ', '), '],'));
            fprintf(fid, strcat(' t_arrival = [',strjoin(string([S_epoch.arrival]),  ', '), '],'));
            fprintf(fid, strcat(' served = [',   strjoin(string([P_epoch.id]),       ', '), ']\n'));
            fclose(fid);
        end
        %=================================================================================


        % Run   
		n_sending = 0; % nb of SENDING coflows at the end of this epoch
		
		something_new = true; 
        if epoch > 1
            % check if P{epoch} is different from P{epoch-1}
            something_new = ~isequal(sort([P{epoch}.id]), sort([P{epoch-1}.id]));
            %something_new
        end
		
        if ~isempty(P_epoch) %&& something_new
		
		
			if OptimIn.showEpochInfo
				for c = P_epoch    
					fprintf("\t\tc%d: %s, ", c.id, c.addParam.status); % display flow volume
					%fprintf(['volumes = [' repmat('%.4f,',1,numel([c.flows.volume])) ']\n'], [c.flows.volume]);
                    fprintf(strcat('flow volumes: [', strjoin(string([c.flows.volume]), ', '), ']\n'));
				end
            end
            
            %=================================================================================
            % printOutput          
            if OptimIn.printOutput
                fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
                fprintf(fid, "\t\tc%d: %s, ", c.id, c.addParam.status);
                fprintf(fid, strcat('flow volumes: [', strjoin(string([c.flows.volume]), ', '), ']\n'));
                fclose(fid);
            end
            %=================================================================================
            switch mod_name
                % Proposed heuritics - DCoflow
                case {'heu_v1_min_link','heu_v1_min_sum_negative','heu_v1_min_sum_congested'...
                      'heu_v2_min_link','heu_v2_min_sum_negative','heu_v2_min_sum_congested'}   
                    OptimIn.heu_version = mod_name(1:6);        % choice of heuristic version: 'heu_v1'/'heu_v2'
                    OptimIn.heu_xstar_choice = mod_name(8:end); % choice of xstar: 'min_link'/'min_sum_negative'/'min_sum_congested'                                   
                    out{mm} = ResourceAllocationAlgos.Trung.online.fon_dcoflow(OptimIn, fabric, P_epoch, current_slot);
                    out{mm}.ini_order = out{mm}.order;
                    out{mm}.ini_order_star = out{mm}.order_star;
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
                    
                % CDS-LPA [Tseng2019]: Approximation of CDS-LP (continuous variables), direct allocation 
				case 'maxCdsRelax'
					temp = ResourceAllocationAlgos.Trung.online.fon_maxcds_optim(OptimIn, fabric, P_epoch, 'S', current_slot);
					temp.method = 'maxCdsRelax';
					out{mm} = temp;
					% fprintf('maxCdsRelax\n');
                    isAllocSuccess = temp.isAllocSuccess; % flag indicating if at least one coflow is accepted
                    if isAllocSuccess
                        out{mm}.zn      = temp.zn;
                        out{mm}.ccts    = temp.ccts;
                        out{mm}.nac     = temp.nac;
                        out{mm}.rejects = temp.rejects; 
                        out{mm}.accepts = temp.accepts; 
                    end

				% CDS-LPA [Tseng2019]: CDS-LP, exact solution (binary variables), direct allocation     
				case 'maxCdsOptim' 
					temp = ResourceAllocationAlgos.Trung.online.fon_maxcds_optim(OptimIn, fabric, P_epoch, 'N', current_slot);
					temp.method = 'maxCdsOptim';
					out{mm} = temp;
					% fprintf('maxCdsOptim\n');
                    isAllocSuccess = temp.isAllocSuccess; % flag indicating if at least one coflow is accepted
                    if isAllocSuccess
                        out{mm}.zn      = temp.zn;
                        out{mm}.ccts    = temp.ccts;
                        out{mm}.nac     = temp.nac;
                        out{mm}.rejects = temp.rejects; 
                        out{mm}.accepts = temp.accepts; 
                    end
            end

            %=================================================================================
            % REMOVE LATE COFLOWS FROM THE ORDER (only applies for DCoflow)
            %=================================================================================
            if OptimIn.mod_option.(mod_name).runPredictCct && ~isempty(out{mm}.order_star)

                % Initial guess, with only CCTs, without backtracking
                out{mm}.ini_ccts = ...
                    ResourceAllocationAlgos.Trung.online.onEvalCctFromOrder(fabric, P_epoch, out{mm}.order); 
                out{mm}.ini_zn = (out{mm}.ini_ccts <= P_deadlines);
                out{mm}.ini_nac = sum(out{mm}.ini_zn);
                out{mm}.ini_order_star = find(out{mm}.ini_ccts > P_deadlines); % sigma^star: coflows that do not meet their deadlines

                out{mm}.pred_ccts = out{mm}.ini_ccts;			% predicted CCTS (without running alloc algo)
                out{mm}.order_star = out{mm}.ini_order_star;
                
                %=================================================================================
                % printOutput          
                if OptimIn.printOutput 
                    fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
                    fprintf(fid, "\t\tRUN RemoveLateCoflow");
                    fprintf(fid, strcat(' with sigma = [', strjoin(string(out{mm}.order), ', '), ']'));
                    fprintf(fid, strcat(' and sigma* = [', strjoin(string(out{mm}.order_star), ', '), ']\n'));
                    fclose(fid);
                end
                %=================================================================================

                % Backtrack to remove rejected coflows from the order
                while ~isempty(out{mm}.order_star)
                    kstar = out{mm}.order_star(1);              % first coflow in sigma^star
                    kstar_id = find(out{mm}.order == kstar);    % id of k^star in sigma

                    % Calculate the CCT of sigma(k^star)
                    temp = ResourceAllocationAlgos.Trung.online.onEvalCctFromOrder(fabric, P_epoch, out{mm}.order(1:kstar_id));
                    kstar_cct = temp(kstar_id); % note: the order in temp is 1:n_coflows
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
                
                %=================================================================================
                % printOutput          
                if OptimIn.printOutput 
                    fid = fopen('+ResourceAllocationAlgos/+Trung/comparison/log.txt', 'a+');        
                    fprintf(fid, "\t\tEND OF RemoveLateCoflow:");
                    fprintf(fid, strcat(' sigma = [', strjoin(string(out{mm}.order), ', '), ']\n'));
                    %fprintf(fid, strcat(' and sigma* = [', strjoin(string(out{mm}.order_star), ', '), ']\n'));
                    fclose(fid);
                end
                %=================================================================================
                
            end 

            %=================================================================================
            % GREEDY ALLOCATION
            %=================================================================================    
            if OptimIn.mod_option.(mod_name).runAllocation
						
				% if OptimIn.showEpochInfo
                    % for c = P_epoch    
                        % fprintf("\t\t c%d: %s, ", c.id, c.addParam.status); % display flow volume
						% fprintf(['volumes = [' repmat('%.4f,',1,numel([c.flows.volume])) ']\n'], [c.flows.volume]);
                    % end
                % end

                % run greedy
                greedy_out_epoch = ResourceAllocationAlgos.Trung.online.onGreedy(...
									OptimIn, fabric, P_epoch, out{mm}.order, current_slot);
                
                % save greedy solution in each epoch                        
                greedy_out{epoch} = greedy_out_epoch; 
                
                % flag indicating if at least one coflow is accepted
                isAllocSuccess = greedy_out_epoch.alloc_success; 
                
                % take allocation outputs
                if isAllocSuccess
                    out{mm}.zn      = greedy_out_epoch.zn;
                    out{mm}.ccts    = greedy_out_epoch.ccts;
                    out{mm}.nac     = greedy_out_epoch.nac;
                    out{mm}.rejects = greedy_out_epoch.rejects; 
                    out{mm}.accepts = greedy_out_epoch.accepts; 
                end    
            end % end if runAllocation
     
            %=================================================================================
            % IF ALLOCATION SUCCESS, UPDATE REMAINING VOLUME & STATUS OF COFLOWS AT end_of_next_slot
            %================================================================================= 
            if isAllocSuccess
                
				%---------------------------------------------------------------------------------
                % update status of all coflows after success allocation for the next time slot
				%---------------------------------------------------------------------------------
                % REJECTED
                for ii = out{mm}.rejects
                    c = coflows(ii);
                    c.addParam.status = "rejected";
                end
				% ACCEPTED
				for ii = out{mm}.accepts
					c = coflows(ii);
					c.addParam.status = "accepted";
					
					% keep track of c_t_start and c_t_end
					c.addParam.vec_t_start = [c.addParam.vec_t_start, c.addParam.c_t_start];
					c.addParam.vec_t_end   = [c.addParam.vec_t_end, c.addParam.c_t_end];
					
					%---------------------------------------------------------------------------------
					% update remaining volume of accepted coflows at end_of_next_slot
					%---------------------------------------------------------------------------------
					for f = c.flows
                        f_start = c.addParam.f_t_start(f.id);
                        f_end = c.addParam.f_t_end(f.id);

                        % remaining volume (note: f_rates is always 1 with greedy allocation)
						end_of_next_slot = current_slot(2) + slot_duration; % next decision time
                        if OptimIn.allowPreemption % PREEMPTION ALLOWED
                            if f_start < end_of_next_slot % flow f starts before end_of_next_slot 
                                f.volume = max(0, f.volume - 1*slot_duration);
                                f.remainingVolume = f.volume;
                            end 
                        else % PREEMPTION NOT ALLOWED
                            if f_start < end_of_next_slot % flow f starts before end_of_next_slot 
                                f_time_passed = min(end_of_next_slot, f_end) - f_start; % 'min' in case f finishes in the middle of a slot
                                f.volume = max(0, f.volume_initial - 1*f_time_passed);
                                f.remainingVolume = f.volume;
                            end
                        end
                    end % end loop through f = c.flows
                    
                    % change status of c to 'finished' if zero volume remains
                    if ~any([c.flows.volume])
                        c.addParam.status = "finished";
                        c.departure = c.addParam.c_t_end;
                    end
					%---------------------------------------------------------------------------------
				end % end loop through accepted coflows	
            %---------------------------------------------------------------------------------    
            else % unsuccessful allocation for all coflows due to the unavailability of fabric links
                out{mm}.zn      = zeros(1, P_epoch_n_coflows);
                out{mm}.ccts    = zeros(1, P_epoch_n_coflows);
                out{mm}.nac     = 0;
                out{mm}.rejects = []; %1:P_epoch_n_coflows; %[P_epoch.id]; 
                out{mm}.accepts = []; 

                % update status of all coflows in P_epoch to "waiting"
                for c = P_epoch
                    c.addParam.status = "waiting";
                end
            end % end if isAllocSuccess
                
			%=================================================================================
			% Summary of accepts/rejects/finishes in this epoch  			
			%=================================================================================				   
			accepts_epoch = out{mm}.accepts; % P_coflows_ids(out{mm}.accepts); % real ids of accepted coflows in this epoch
			rejects_epoch = out{mm}.rejects; %P_coflows_ids(out{mm}.rejects); % real ids of accepted coflows in this epoch
            if OptimIn.showEpochInfo
                fprintf(['\t order = [' repmat('%d,',1,numel(out{mm}.order)) '],'], out{mm}.order);
                fprintf([' accepts = [' repmat('%d,', 1, numel(accepts_epoch)) '],'], accepts_epoch);
                fprintf([' rejects = [' repmat('%d,', 1, numel(rejects_epoch)) ']\n'], rejects_epoch);
            end
			Final.variant.(mod_name).out{epoch} = out{mm};		
			Final.variant.(mod_name).accepts_epoch{epoch} = accepts_epoch;
			Final.variant.(mod_name).rejects_epoch{epoch} = rejects_epoch;
			%=================================================================================
		else 
			% if P_epoch is empty
			out{mm} = {};

        end % end if ~isempty(P_epoch)
		
		%=================================================================================
        % UPDATE OF COFLOW STATUS AT NEXT_DECISION_TIME
		%=================================================================================
        n_responses = 0;
        finishes_epoch = [];  
        end_of_next_slot = current_slot(2) + slot_duration; % next decision time
		
        for c = S_epoch_cum %original_coflows

            % REJECTED: if the deadline of a coflow is passed
            if ~strcmp(c.addParam.status, "finished") && c.deadline <= current_slot(1)
                c.addParam.status = "rejected";
            end 
			
            if ~strcmp(c.addParam.status, "rejected")
                % FINISHED in this epoch							
                if c.departure >= current_slot(1) && c.departure <= current_slot(2)
                   finishes_epoch = [finishes_epoch, c.id];
                end
				
				% SENDING: c starts before and finishes after end_of_next_slot => sending
                if strcmp(c.addParam.status, "accepted") && ...%~strcmp(c.addParam.status, "finished") && ...
                        c.addParam.c_t_start <= end_of_next_slot && c.addParam.c_t_end > end_of_next_slot		
                    c.addParam.status = "sending";
                    n_sending = n_sending + 1;
					
					if OptimIn.showEpochInfo
						fprintf(['\t\t c%d: [start, end] = [' repmat('%.4f,',1, 2) ']\n'], c.id, [c.addParam.c_t_start, c.addParam.c_t_end]);
					end
                end		

                % PENDING: c starts after end_of_next_slot
                if strcmp(c.addParam.status, "accepted") && ...%~strcmp(c.addParam.status, "finished") && ...
                        c.addParam.c_t_start >= end_of_next_slot % c_proc_start(ii) >= current_slot(2)    
                    c.addParam.status = "pending";
                end
				
            end
			
            % Nb of responsed coflows (either accepted or rejected)
            if strcmp(c.addParam.status, "finished") || strcmp(c.addParam.status, "rejected")
                n_responses = n_responses + 1; 
            end
			
			% Append t_release of FINISHED and SENDING coflows to release dates
			if strcmp(c.addParam.status, "finished") || strcmp(c.addParam.status, "sending")
				OptimIn.t_release = [OptimIn.t_release; c.addParam.t_release];
			end
			
        end % end loop of c in S_epoch_cum
		
		% Final release dates
		if size(OptimIn.t_release, 1) > 1
			OptimIn.t_release = max(OptimIn.t_release);
		end
		% If preemption is allowed, all links are liberated at the beginning of each slot
		if OptimIn.allowPreemption
			OptimIn.t_release = zeros(1, n_links);
		end	
		%=================================================================================

        if OptimIn.showEpochInfo
			P_epoch_status = {};
			for ii = 1:length(P_epoch)
				P_epoch_status{end+1} = P_epoch(ii).addParam.status;
			end	
            fprintf("\t end_epoch_status = ["); fprintf("'%s', ", P_epoch_status{:}); fprintf("]\n")
            fprintf(['\t finished = [' repmat('%d,', 1, numel(finishes_epoch)) ']\n'], finishes_epoch);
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
			
			% Update cct and cct_norm of finished coflow
			if strcmp(c.addParam.status, "finished") 
				c.addParam.cct 		= c.addParam.c_t_end - c.addParam.c_t_start;
				c.addParam.cct_norm = round(c.addParam.cct/c.addParam.CCT0, 4);
			end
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
    
    % ccts and normalized ccts
    tmp1 = zeros(1, n_coflows);
	tmp2 = zeros(1, n_coflows);
    for ci = Final.variant.(mod_name).finishes
		c = coflows(ci);
        tmp1(c.id) = c.departure - c.arrival; 
		tmp2(c.id) = c.addParam.cct_norm;
    end
    Final.variant.(mod_name).ccts = tmp1;
	Final.variant.(mod_name).cct_norm_vec = tmp2;
	%=================================================================================
	
    if OptimIn.showSummary 
        fprintf('Summary of %s\n', mod_name);
        fprintf('\t slot_duration = %.2f, accept rate = %.4f\n', slot_duration, Final.variant.(mod_name).rac);
        fprintf(['\t %d finishes = [' repmat('%d,', 1, numel(finishes)) ']\n'], numel(finishes), finishes);
        fprintf(['\t %d rejects = [' repmat('%d,', 1, numel(rejects)) ']\n'], numel(rejects), rejects);
    end
	
	%=================================================================================
	% Detailed coflow table
	%=================================================================================
	% c.id c.numFlows c.addParam.CCT0 c.addParam.cct_norm
	if OptimIn.buildCoflowTable
		cotable.(mod_name).cid     = [coflows.id]';  
		cotable.(mod_name).n_flows = [coflows.numFlows]'; 
		tmp = zeros(n_coflows, 1);
		for c = S_epoch_cum
			tmp(c.id) = c.addParam.CCT0; 
		end
		cotable.(mod_name).CCT0     = tmp; 
		cotable.(mod_name).cct_norm = (Final.variant.(mod_name).cct_norm_vec)';
		clearvars tmp;
	end
	%=================================================================================
    
    % Reset coflows
    if n_methods > 1
        ResourceAllocationAlgos.Trung.online.onResetArchitecture(fabric, coflows);
    end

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
Final.cct_norm_avg = zeros(n_methods, 1);
Final.time = zeros(n_methods, 1);

for mm = 1:n_methods
    mod_name = mod_names{mm}; 
    Final.nac(mm) 			= Final.variant.(mod_name).nac;
	Final.rac(mm) 			= Final.variant.(mod_name).rac;
    Final.cct_avg(mm) 		= round(sum(Final.variant.(mod_name).ccts)/Final.nac(mm), 4);
	Final.cct_norm_avg(mm) 	= round(sum(Final.variant.(mod_name).cct_norm_vec)/Final.nac(mm), 4);
	Final.time(mm) 			= Final.variant.(mod_name).time; 
end

if OptimIn.buildFinalTable 
	T_final = table(mod_names, Final.nac, Final.rac, Final.cct_avg, Final.cct_norm_avg, Final.time); 
	T_final.Properties.VariableNames = {'method','nac','rac','cct_avg','cct_norm_avg','time'};
	% writetable(T_final, strcat(base_path, '/results/temp.txt'), 'Delimiter', ' ') 
    % writetable(T_final, strcat(base_path, '/results/online_results/', in_result_file), 'Delimiter', ' ');
    writetable(T_final, T_final_file, 'Delimiter', ' ');
	fprintf("Total time = %.3f minutes\n", t_total/60);
    
	T_final
end


%% Detailed coflow table 
if OptimIn.buildCoflowTable
    preci = 4;
    for mm = 1:n_methods
        mod_name = mod_names{mm};
        mm_table = table(cotable.(mod_name).cid, cotable.(mod_name).n_flows, ...
						round(cotable.(mod_name).CCT0, preci),...
						round(cotable.(mod_name).cct_norm, preci),...
						cotable.(mod_name).zn ...
        );
        % table of method mm
        mm_table.Properties.VariableNames = {'cid','n_flows','CCT0','cct_norm','zn'};
        CoflowTable.(mod_name) = mm_table;
        % write mm_table to text file
        % writetable(mm_table, strcat(base_path,'/results/online_results/on_nopreempt_',mod_name,'.txt'), 'Delimiter',' ');  
        writetable(mm_table, strcat(cotable_file, mod_name,'.txt'), 'Delimiter',' ');
    end
    clearvars mm_table;
end















