classdef onlineCoflowSimulator < handle
    %SIMSYSTEM Summary of this class goes here
    %   Detailed explanation goes here
        
    properties
        ordering_algorithm
        DCoflow_method
        LWPTBL_params
        allocation_algorithm
        online_policy_name
        policy
        allocator
        is_dl_aware
        varys_dl;
        active
        fabric
        coflows
        incoming_coflows
        all_coflows
        new_coflows
        ID_list
        arrival_times
        deadlines
        delta_T_arrivals
        k_last
        n_coflows
        sim_clock
        finished
        unfinished
        rejected
        B_origin
        B
        final_ccts
        prio_table
        prio_idx
        dl_coflows_outputs
        dl_coflows_outputs_idx
        n_flows_by_coflows
        n_flows
        tot_n_coflows
        tot_n_flows        
        index_bases
        Flows
        tot_f_ended
        n_steps
        verbose
        f_active
        E_star_list = [];
        d_avg_max_length
        d_avg_last_idx
        d_avg_ccts
        s_charge_len
        sys_charge
    end
    
    methods
        
        function obj = onlineCoflowSimulator()
            %SIMSYSTEM Construct an instance of this class
            %   Detailed explanation goes here
            obj.ordering_algorithm    = 'one_paris';
            obj.DCoflow_method        = [];
            obj.LWPTBL_params         = [];
            obj.allocation_algorithm  = 'greedy';
            obj.online_policy_name    = 'full_update';
            obj.allocator             = [];
            obj.policy                = [];
            obj.is_dl_aware           = false;
            obj.varys_dl              = false;
            obj.fabric                = [];
            obj.coflows               = [];
            obj.n_coflows             = 0;
            obj.n_flows               = 0;
            obj.incoming_coflows      = [];
            obj.all_coflows           = [];
            obj.new_coflows           = [];
            obj.k_last                = 0;
            obj.d_avg_max_length      = 0;
            obj.d_avg_last_idx        = 0;
            obj.d_avg_ccts            = [];
            obj.s_charge_len          = 0;
            obj.sys_charge            = [];
        end
        
        function new_allocator = createAllocator(obj,sim_config)
            name = sim_config.allocation_algorithm;
            switch name
                case 'greedy'
                    new_allocator = greedyAllocator(obj);
                case 'varys'
                    new_allocator = varysAllocator(obj);
                otherwise
                    error('%s allocator not defined\n',name);
            end
        end
        
        function new_policy = createPolicy(obj,sim_config)
            name = sim_config.online_policy_name;
            switch name
                case 'full_update'
                    new_policy = fullUpdatePolicy(obj);
                case 'conservative'
                    new_policy = conservativePolicy(obj);
                case 'time_weighted'
                    if isfield(sim_config,'alpha_weight')
                        new_policy = timeWeightedPolicy(obj,sim_config.alpha_weight);
                    else
                        new_policy = timeWeightedPolicy(obj);
                    end
                otherwise
                        error('%s policy not defined\n',name);
            end
        end
        
        function events = applyPolicy(obj,events)
            % test sys_charge
            obj.n_steps = obj.n_steps+1;
            
            % test for plot
            if obj.n_steps +1 > obj.s_charge_len
                add_length = ceil(obj.s_charge_len/2);
                obj.s_charge_len = obj.s_charge_len + add_length;
                new_chunk = zeros(1,add_length);
                old_chunk = obj.sys_charge;
                obj.sys_charge = [old_chunk new_chunk];
            end            
            
            events = obj.policy.applyPolicy(events);
            
            obj.sys_charge(obj.n_steps+1) = obj.n_coflows;
        end
        
        function is_admitted = admitThisCoflow(obj,c)
            is_admitted = true;
            if obj.varys_dl
                B_shadow = obj.shadowVarysDLAllocation();
                current_gamma = utils.computeGamma(c,c.getFlowsVolume,B_shadow);
                deadline_duration = (c.deadline - obj.sim_clock.time)...
                    *obj.sim_clock.time_unit;
                if round(current_gamma - deadline_duration,5) > 0
                    is_admitted = false;
                end
            end
        end
        
        function B_shadow = shadowVarysDLAllocation(obj)
            B_shadow = obj.B;
            for c = obj.coflows
%             %for k = admitted_coflows
%                 c_idx = find([obj.coflows.id] == k);
%                 c = obj.coflows(c_idx);
                current_gamma = utils.computeGamma(c,c.getFlowsVolume,B_shadow);
                % case of coflow blocked by a higher priority coflow
                if current_gamma == inf
                    % No allocation for this coflow
                    continue;
                end
                % coflow has some resource available: allocate bandwidth to
                % its flows according to MADD with deadline
                current_gamma = (c.deadline - obj.sim_clock.time)...
                    *obj.sim_clock.time_unit;
                j = obj.index_bases(c.id);
                for f = c.flows
                    j = j+1;
                    if obj.Flows(j).state
                        f_links = obj.Flows(j).IO;
                        rate = f.volume / current_gamma;
                        if sum(B_shadow(f_links)<rate)
                            rate = min(B_shadow(f_links));
                        end
                        % precision management
                        if rate < 1e-5
                            rate = 0;
                        end
                        %ocs.Flows(j).rate = rate;
                        if rate                            
                            % Update bandwidth on path
                            B_shadow(f_links) = max(B_shadow(f_links)-rate,0);
                            % precision management
                            for l = f_links
                                if B_shadow(l) <= 1e-5
                                    B_shadow(l) = 0;
                                end
                            end
                        end
                    end
                end
            end
        end
        
        function new_admission = addNewCoflows(obj)
            current_delta_T = obj.sim_clock.current_delta_T;
            current_coflows_idx = obj.delta_T_arrivals == current_delta_T;
            obj.new_coflows = obj.incoming_coflows(current_coflows_idx);
            is_rejected = false(length(obj.new_coflows));
            
            for k = 1:length(obj.new_coflows)
                c = obj.new_coflows(k);
                % TEST VARYS WITH DEADLINES
                if ~obj.admitThisCoflow(c)
                    c_id = c.id;
                    % - store rejected state
                    is_rejected(k) = true;
                    % - add to rejected coflows
                    obj.rejected = union(obj.rejected,c_id);
                    % - manage in Flows structure
                    c_base = obj.index_bases(c_id);
                    c_f_range = c_base+1:c_base+obj.n_flows_by_coflows(c_id);
                    for j = c_f_range
                        obj.Flows(j).state = 0;
                    end
                    % Store the final CCT of coflow
                    obj.final_ccts(c_id) = 0;
                    % Update the set of indexes for finished coflows
                    obj.finished = union(obj.finished,c_id);
                    % Update the departure date of c
                    c.departure = obj.sim_clock.time;
                    if obj.verbose
                        fprintf('Coflow # %d rejected \n',c_id);
                    end 
                    % manage still active deadlines if simulator is deadline aware
                    if obj.is_dl_aware
                        % set of indexes that match the rejected coflow's
                        % deadline
                        is_dl_idx = [obj.all_coflows.deadline] == c.deadline;
                        % set of corresponding coflows IDs
                        is_dl_ids = obj.ID_list(is_dl_idx);
                        if prod(ismember(is_dl_ids,obj.finished))
                            % If all coflows with this deadline are
                            % finished, remove the deadline from deadlines
                            % list
                            obj.deadlines(obj.deadlines == c.deadline) = [];
                        end
                    end
                    % Update total number of finished flows
                    obj.tot_f_ended = obj.tot_f_ended+c.numFlows;
                    % END TEST VARYS DEADLINES
                    continue;
                end
                obj.k_last=obj.k_last+1;
                obj.coflows(obj.k_last) = c;
            end
            % Remove rejected coflows from new coflows list
            obj.new_coflows(is_rejected) = [];
            
            obj.n_coflows = length(obj.coflows);
            obj.n_flows = sum([obj.coflows.numFlows]);            
            obj.incoming_coflows(current_coflows_idx) = [];
            obj.arrival_times(current_coflows_idx)    = [];
            obj.delta_T_arrivals(current_coflows_idx) = [];
            %obj.active = ~isempty(obj.new_coflows);
            new_admission = ~isempty(obj.new_coflows);
        end
        
        function new_order = computePriorities(obj,fabric,coflows)
            default_algorithm = 'one_paris';            
            switch obj.ordering_algorithm
                case 'one_paris'
                    new_order = CoflowOrderAlgos...
                        .OneParis.oneParis_sorting(fabric,coflows);
                
                case 'sincronia'
                    new_order = CoflowOrderAlgos...
                        .WeightBasedAlgos.sincronia_BSSI(fabric,coflows);
                
                case 'bottleneck_cv'
                    new_order = CoflowOrderAlgos...
                        .WeightBasedAlgos.bottleneck_online_cv(fabric,coflows);
                
                case 'varys'
                    if obj.varys_dl
                        new_order = [obj.coflows.id];
                    else
                        new_order = CoflowOrderAlgos...
                            .Varys.varys_SEBF_online(obj);
                    end
                    
                case 'E_constrained_BSSI'
                    new_order = E_constrained_BSSI_online(fabric,coflows,obj);
                
                case 'max_slack_BSSI'
                    new_order = max_slack_BSSI_online(fabric,coflows,obj);
                    
                case 'DCoflow'
                    obj.dl_coflows_outputs_idx = obj.dl_coflows_outputs_idx+1;
                    
                    outputs = CoflowOrderAlgos...
                              .DeadlineAwareAlgos.dcoflow_online(fabric,coflows,obj);
                          
                    obj.dl_coflows_outputs{obj.dl_coflows_outputs_idx} = outputs;
                    new_order = [outputs.order outputs.pred_rejects];
                case 'cs_mha'
                    obj.dl_coflows_outputs_idx = obj.dl_coflows_outputs_idx+1;
                    
                    outputs = CoflowOrderAlgos...
                              .DeadlineAwareAlgos.csmha_online(fabric,coflows,obj);
                    
                    obj.dl_coflows_outputs{obj.dl_coflows_outputs_idx} = outputs;
                    new_order = outputs.order;
                    
                case 'v6_deadline' %%% test Afaf
                     new_order = CoflowOrderAlgos...
                                 .DeadlineAwareAlgos.v6_deadline(fabric,coflows, obj);
                             
                case 'LWPTBL_algo_v6'
                    new_order = CoflowOrderAlgos...
                                .WeightBasedAlgos.LWPTBL_algo_v6(fabric,coflows);
                            
                otherwise
                    warning('Ordering algorithm not defined: using %s instead\n',...
                        default_algorithm)
                    new_order = CoflowOrderAlgos...
                                .OneParis.oneParis_sorting(fabric,coflows);
            end
            %obj.active = ~isempty(new_order);
        end
        
        function obj = initialize(obj,sim_config,varargin)
            % Verbose
            obj.verbose = false;
            switch nargin
                case 3
                    obj.verbose = varargin{1};
            end
            
            obj.ordering_algorithm = sim_config.ordering_algorithm;
            
            if strcmp(sim_config.allocation_algorithm,'varys') && ...
                    ~strcmp(sim_config.ordering_algorithm,'varys')
                warning('Varys allocation can only be done with Varys ordering algorithm. Thus, allocation_algorithm is set to greedy instead ... \n');
                obj.allocation_algorithm = 'greedy';
            else
                obj.allocation_algorithm = sim_config.allocation_algorithm;
            end
            
            if strcmp(sim_config.ordering_algorithm,'DCoflow')
                default_DCoflow_method = 'heu_v2_min_link';
                if ~obj.is_dl_aware
                    obj.is_dl_aware        = true;
                end
                if ~isfield(sim_config,'DCoflow_method')
                    warning('DCoflow method not specified. Default method set to %s ...\n'...
                        , default_DCoflow_method);
                    obj.DCoflow_method = default_DCoflow_method;                    
                else
                    implemented_methods = {'heu_v2_min_link',...
                        'heu_v2_min_sum_negative',...
                        'heu_v2_min_sum_congested'};
                    if ~sum(strcmp(sim_config.DCoflow_method,implemented_methods))
                        warning('Unknown DCoflow method. Default method set to %s ...\n'...
                            , default_DCoflow_method);
                        obj.DCoflow_method = default_DCoflow_method;
                    else
                        obj.DCoflow_method = sim_config.DCoflow_method;
                    end
                end
            end
            
            if strcmp(sim_config.ordering_algorithm,'cs_mha') && ~obj.is_dl_aware
                obj.is_dl_aware = true;
            end
            
            if strcmp(sim_config.ordering_algorithm,'varys') ...
                    && isfield(sim_config,'varys_method')
                if strcmp(sim_config.varys_method,'varys_dl')
                    obj.varys_dl = true;
                    obj.is_dl_aware = true;
                end
            end
            
            if strcmp(sim_config.ordering_algorithm,'v6_deadline')
                default_LWPTBL.alpha  = 0.7;
                default_LWPTBL.beta   = 0.2;
                default_LWPTBL.ppower = 5;
                if ~isfield(sim_config,'LWPTBL_params')
                    obj.LWPTBL_params = default_LWPTBL;
                else
                    if ~isfield(sim_config.LWPTBL_params,'alpha')
                        obj.LWPTBL_params.alpha = default_LWPTBL.alpha;
                    else
                        obj.LWPTBL_params.alpha = sim_config.LWPTBL_paramas.alhpa;
                    end
                    if ~isfield(sim_config.LWPTBL_params,'beta')
                        obj.LWPTBL_params.beta = default_LWPTBL.beta;
                    else
                        obj.LWPTBL_params.beta = sim_config.LWPTBL_paramas.beta;
                    end
                    if ~isfield(sim_config.LWPTBL_params,'ppower')
                        obj.LWPTBL_params.ppower = default_LWPTBL.ppower;
                    else
                        obj.LWPTBL_params.ppower = sim_config.LWPTBL_paramas.ppower;
                    end
                end
            end
            
            obj.online_policy_name = sim_config.online_policy_name;
            obj.policy = obj.createPolicy(sim_config);
            obj.allocator = obj.createAllocator(sim_config);
            obj.fabric = sim_config.fabric;
            obj.sim_clock = sim_config.clock;
            obj.incoming_coflows = sim_config.incoming_coflows;
            obj.all_coflows      = obj.incoming_coflows;
            obj.ID_list          = [obj.all_coflows.id];
            % Total number of coflows during the simulation
            obj.tot_n_coflows = length(obj.incoming_coflows);
            obj.arrival_times = [obj.incoming_coflows.arrival];
            
            obj.delta_T_arrivals = ceil(obj.arrival_times/obj.sim_clock.delta_T_time);
            if obj.is_dl_aware
                obj.deadlines = unique([obj.incoming_coflows.deadline]);
            end
            obj.coflows = network_elements.Coflow.empty(obj.tot_n_coflows,0);
            obj.prio_table = cell(length(unique([obj.arrival_times])),1);
            obj.prio_idx   = 0;
            obj.dl_coflows_outputs = cell(length(unique([obj.arrival_times])),1);
            obj.dl_coflows_outputs_idx = 0;
            obj.d_avg_max_length = obj.tot_n_coflows;
            obj.d_avg_ccts = zeros(1,obj.d_avg_max_length);
            obj.d_avg_last_idx = 0;
            obj.s_charge_len = 500;
            obj.sys_charge = zeros(1,obj.s_charge_len);
            
            % Link capacities
            tmp = [[obj.fabric.machinesPorts.ingress] [obj.fabric.machinesPorts.egress]];
            obj.B_origin = [tmp.linkCapacity];
            obj.B = obj.B_origin;
            
            % Initializing the final cct of each coflow to zero
            obj.final_ccts = zeros(1,obj.tot_n_coflows);
            
            % Store the number of flows by coflows
            obj.n_flows_by_coflows = [obj.incoming_coflows.numFlows];
            
            % number of flows
            obj.tot_n_flows = sum(obj.n_flows_by_coflows);
            
            % Array that stores the offset of flows according to their coflows
            obj.index_bases = [0 cumsum(obj.n_flows_by_coflows(1:obj.tot_n_coflows-1))];
            
            % Set of indexes of finished coflows
            obj.finished=[];
            
            % Set of indexes of unfinished coflows sorted by priorities
            obj.unfinished = [];
            
            % active state of the system
            obj.active = ~isempty(obj.unfinished);
            
            % Set of active flows
            obj.f_active = [];
            
            % Set of rejected coflows (in the deadline aware scenario)
            obj.rejected = [];
            
            % Flows structure to manipulate:
            if obj.verbose
                fprintf('Instanciating Flows structure ... ');
            end
            
            obj.Flows = struct('id',num2cell(1:obj.tot_n_flows),...
                'c_id',num2cell(zeros(1,obj.tot_n_flows)),'IO',zeros(1,2),...
                'volume',num2cell(zeros(1,obj.tot_n_flows)),...
                'fct',num2cell(zeros(1,obj.tot_n_flows)),...
                'state', num2cell(ones(1,obj.tot_n_flows)),...
                'c_state',num2cell(ones(1,obj.tot_n_flows)),...
                'active',num2cell(zeros(1,obj.tot_n_flows)),...
                'rate',num2cell(zeros(1,obj.tot_n_flows)));
            
            if obj.verbose
                fprintf('Flows struct created ... \n');
            end
            
            % Fill the structure
            if obj.verbose
                fprintf('Filling the structure ....');
            end
            
            j = 0;
            for c = obj.incoming_coflows
                for f = c.flows
                    j = j+1;
                    obj.Flows(j).c_id = c.id;
                    obj.Flows(j).IO = f.links;
                    obj.Flows(j).volume = f.volume_initial;
                end
            end
            
            if obj.verbose
                fprintf('Flows struct filled ...\n');
            end
            
            % Counter for number of ended flows:
            obj.tot_f_ended = 0;
            
            % Counter for number of steps:
            obj.n_steps = 0;
        end
        
        function obj = applyAllocation(obj)
            
            % Number of finished flows during the update
            n_f_ended = 0;
            
            % Store the number of finished coflows:
            len_finished = length(obj.finished);
            
            % Update fcts, remaining volume, rate and state of all flows that are
            % not finished
            time_unit = obj.sim_clock.time_unit;
            time_interval  = time_unit*obj.sim_clock.time_since_last_action;
            for k = obj.unfinished
                c_late = false;
                c_is_deadline = false;
                c_idx = [obj.coflows.id] == k;
                c = obj.coflows(c_idx);
                c_state = 0;
                if obj.is_dl_aware
                    c_is_deadline = c.deadline >= 0 && ...
                        c.deadline <= obj.sim_clock.time;
                end
                k_base = obj.index_bases(k);
                k_f_range = k_base+1:k_base+obj.n_flows_by_coflows(k);
                rem_f = [obj.Flows(k_f_range).state]==1;
                rem_f_range = k_f_range(rem_f);
                for j = rem_f_range
                    if obj.Flows(j).state
                        f = c.flows(j-k_base);
                        f_time_interval = time_interval;
                        if obj.f_active(j)
                            % Update volume of active flows during this step
                            volume         = obj.Flows(j).volume;
                            rate           = obj.Flows(j).rate;
                            f_remaining_time = volume/rate;
                            
                            if f_remaining_time < time_interval
                                f_time_interval = f_remaining_time;
                            end
                            current_f_volume = max(0,round(volume-f_time_interval*rate,5));
                            if current_f_volume <= 1e-5
                                current_f_volume = 0;
                            end
                            c.remaining_vol = max(0,...
                                round(c.remaining_vol - (volume - current_f_volume),5));
                            obj.Flows(j).volume = current_f_volume;
                            %f = c.flows(j-k_base);
                            f.volume = current_f_volume;
                            f.remainingVolume = current_f_volume;
                            f.transmitted_vol = max(0,...
                                round(f.volume_initial - f.remainingVolume,5));                            
                        end
                        % Reset rate of flow to zero for next step
                        obj.Flows(j).rate = 0;
                        % Reset active state to zero for next step
                        obj.Flows(j).active = 0;
                        % Update flow completion time
                        obj.Flows(j).fct = obj.Flows(j).fct + f_time_interval;
                        f.fct = obj.Flows(j).fct;
                        
                        if ~obj.Flows(j).volume % flow ends now
                            % Update the unfinished flow status
                            obj.Flows(j).state = 0;
                            n_f_ended = n_f_ended+1;
                            obj.n_flows = obj.n_flows-1;
                        elseif ~c_state
                            % There is at least one unfinished flow for this
                            % coflow, thus the coflow is still active for next step
                            % if its deadline is still feasible
                            if ~ c_is_deadline
                                c_state = 1;
                            else
                                if ~c_late
                                    c_late = true;
                                end
                                % Update the unfinished flow status
                                obj.Flows(j).state = 0;
                                n_f_ended = n_f_ended+1;
                                obj.n_flows = obj.n_flows-1;
                            end
                        end
                    end
                end
                % Update starvation state for coflow
                if c.is_starving
                    c.is_starving = c.remaining_vol == c.volume_initial;
                end
                % Update the current isolation CCT for coflow c
                c.computeCurrentICCT(obj.fabric);
                % Update transmitted volume of coflow c
                c.transmitted_vol = max(0,...
                                round(c.volume_initial - c.remaining_vol,5)); 
                % Check if coflow is finished
                if ~c_state % all flows of coflow are done
                    % Store the final CCT of coflow
                    obj.final_ccts(k) = max([obj.Flows(k_f_range).fct]);
                    % Update the set of indexes for finished coflows
                    obj.finished = union(obj.finished,k);
                    % Remove coflows k from the list of current coflows
                    obj.coflows(c_idx) = [];
                    obj.k_last = obj.k_last - 1;
                    obj.n_coflows = obj.n_coflows-1;
                    c.departure = obj.sim_clock.time;
                    if ~c_late
                        c.remaining_vol = 0;
                    else
                        obj.rejected = union(obj.rejected,k);
                        if obj.verbose
                            fprintf('Coflow # %d rejected \n',k);
                        end
                    end
                    
                    % manage still active deadlines if simulator is deadline aware
                    if obj.is_dl_aware
                        % set of indexes that match the finishing coflow's
                        % deadline
                        is_dl_idx = [obj.all_coflows.deadline] == c.deadline;
                        % set of corresponding coflows IDs
                        is_dl_ids = obj.ID_list(is_dl_idx);
                        if prod(ismember(is_dl_ids,obj.finished))
                            % If all coflows with this deadline are
                            % finished, remove the deadline from deadlines
                            % list
                            obj.deadlines(obj.deadlines == c.deadline) = [];
                        end
                    end
                    
                    % test avg_ccts dynamic value
                    obj.d_avg_last_idx = obj.d_avg_last_idx + 1;
                    if obj.d_avg_last_idx > obj.d_avg_max_length
                        add_length = ceil(obj.d_avg_max_length/2);
                        obj.d_avg_max_length = obj.d_avg_max_length + add_length;
                        new_chunk = zeros(1,add_length);
                        old_chunk = obj.d_avg_ccts;
                        obj.d_avg_ccts = [old_chunk new_chunk];
                    end
                    obj.d_avg_ccts(obj.d_avg_last_idx) = sum(obj.final_ccts)/...
                        length(obj.finished);
                    % end test
                end
            end
            
            % Update the set of unfinished coflows if necessary
            if len_finished < length(obj.finished)
                obj.unfinished = setdiff(obj.unfinished,obj.finished,'stable');
                obj.active = ~isempty(obj.unfinished);
            end
            
            % Reset available bandwidth on all links for next step
            obj.B = obj.B_origin;
            
            % Update total number of finished flows
            obj.tot_f_ended = obj.tot_f_ended+n_f_ended;
            
            if obj.verbose
                
                fprintf('Number of coflows in the system: %d\n',obj.n_coflows);
                
                fprintf('Number of finished flows this step: %d\n', n_f_ended);
                fprintf('Total number of finished flows: %d\n', obj.tot_f_ended);
                fprintf('---------------------------------------------------------\n');
            end
            
            % Reset the time since last update to zero
            obj.sim_clock.time_since_last_action = 0;
            
        end        
    end
end

