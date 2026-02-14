
%% Coflows generation
%load('test_varys.mat');

% Create simulation clock
delta_T = 1; % time slot duration (in number of time units)
sim_clock = simClock(delta_T);

% Generate coflows
%[fabric,incoming_coflows] = generateCoflowsOnline_draft(sim_clock);
%[fabric,incoming_coflows] = map_red_online_generator(10,6,10,1,10,5,10);

%% Simulation settings
OCS_config = [];
% implemented ordering algos:
% % 'one_paris' 'sincronia' 'max_slack_BSSI' 'E_constrained_BSSI'
% 'bottleneck_cv' 'varys' 'DCoflow' 'cs_mha' 'v6_deadline'
% 'LWPTBL_algo_v6'
OCS_config.ordering_algorithm   = 'DCoflow';
OCS_config.DCoflow_method = 'heu_v2_min_sum_negative'; % implemented methods for DCoflow:
                                %  - 'heu_v2_min_link'
                                %  - 'heu_v2_min_sum_negative'
                                %  - 'heu_v2_min_sum_congested'
% LWPTBL parameters if desired:
% OCS_config.LWPTBL_params.alpha= 0.7;
% OCS_config.LWPTBL_params.beta= 0.2;
% OCS_config.LWPTBL_params.ppower= 5;

% implemented allocation algorithms:
%  'greedy', 'varys' (varys is reserved for varys ordering algorithm)
OCS_config.allocation_algorithm = 'greedy'; % 'greedy' 'varys'
%OCS_config.varys_method = 'varys_dl'; % set varys to meet deadline if desired

OCS_config.online_policy_name   = 'full_update';  % implemented policies:
                                                  %  - 'conservative'
                                                  %  - 'full_update'
                                                  %  - 'time_weighted'
%OCS_config.alpha_weight         = 1; % used for time_weighted policy

%% Initializations
OCS_config.clock                = sim_clock;
OCS_config.fabric               = fabric;
OCS_config.incoming_coflows     = coflows;

% Create system:
ocs = onlineCoflowSimulator();

% Set to deadline aware simulation if desired:
% if ~ ocs.is_dl_aware
%     ocs.is_dl_aware = true;
% end

% initialize system:
%ocs.initialize(OCS_config,true);
ocs.initialize(OCS_config);
ocs.is_dl_aware = false;
%% Create first event: arrivals at t = 0 or greater, depends on arrival times
events    = simEvent.empty(0,3);
events(1) = simEvent('arrival',ocs.arrival_times(1),sim_clock);

%% Create first late deadline event (in case of deadline aware simulation):
if ocs.is_dl_aware
    events(2) = simEvent('deadline',ocs.deadlines(1),sim_clock);
end

%% Time loop
count = 0;

while ~isempty(events)
    % Advance clock
    sim_clock.advance_1_delta_T();
    
    % Manage events
    if sim_clock.is_to_manage(events)
        %fprintf('I AM IN !!!!\n\n');
        count = count+1;
        
        events = ocs.applyPolicy(events);
    end   
end

%% Collect results: TODO
%fprintf('I AM OUT !!!!!: number of non empty loops: %d\n',count);

%% Display some plots and results
if ocs.n_steps+1 < ocs.s_charge_len
    ocs.sys_charge(ocs.n_steps+2:end) = [];
end
% figure;
% plot(ocs.sys_charge);
% figure;
% plot(ocs.d_avg_ccts);
% figure;
% plot(ocs.E_star_list);
avg_cct = mean(ocs.final_ccts)
if ocs.is_dl_aware
    n_rejected = length(ocs.rejected)
    accept_rate = (1 - n_rejected/length(ocs.all_coflows))
end
%ocs.E_star_list

% Compute cct of accepted coflows:
% temp = setdiff(ocs.ID_list,ocs.rejected);
% avg_cct_accepted = mean(ocs.final_ccts(temp))

% Reset instance:
utils.resetCoflows(coflows);

% compute new deadline metrics (Afaf)
dlc = [coflows.deadline]*ocs.sim_clock.time_unit % deadlines (in secs)
ccts = ocs.final_ccts
max_diff_cct_dl = max(0,ocs.final_ccts - dlc) % difference between CCTs and deadlines
metric_dl_cct = sum(max_diff_cct_dl)
% min_max_diff_cct_dl = min(max_diff_cct_dl(max_diff_cct_dl>0)) % 











