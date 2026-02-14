% Full list of mod_names:
% mod_names = {'dcoflow_min_all'; 'dcoflow_min_negative'; 'dcoflow_min_congested';...
%              'w_dcoflow_min_all'; 'w_dcoflow_min_negative'; 'w_dcoflow_min_congested';...
%              'dcoflow_dp'; 'dcoflow_mh'; 'sincronia'; 'cs_mha'; 'cs_dp';... 
%              'varys'; 'CdsOptim'; 'CdsRelax'; 'w_CdsOptim'; 'w_CdsRelax'};

% Example of input_path: Path to the local file or folder (not important when NETWORK_SOURCE is 'manual')
% input_path = 'instances/weight/off_random_m1_c5/off_random_m1_c5_in001.txt'; 
% input_path = 'instances/weight/off_synthetic_m1_c5/';


clc
clear all;

for lambda = [2,4,6,8,10] 
    for p2 = [0.2, 0.5, 0.8]

        % Run
        wrapperOnline(...
            {'dcoflow_dp'},                 ... % mod_names:            Set of algorithms to run
            0,                              ... % RUN_SIMULATIONS:      Set to 0 to generate instances only
            1,                              ... % seed_id:              Id of randomness
            'instances/',                   ... % instance_path:        Path to save instances
            0,                              ... % export_recap_table:   S et to 1 to export the result file
            'results/',                     ... % result_table_path:    Path to save the result file
            '',                             ... % change_table_name:    Change the default name of the output table, set to '' to use the default name
            '+Data/tmp/fb_extract.csv',     ... % csv_out:              Path to save the csv file                                                                    
            '+Data/fb/fb_coflows_raw.mat',  ... % fb_raw:               Path to save the csv file     
            'gurobi',                       ... % lp_solver:            LP solver, options: {'cplexmilp', 'intlinprog', 'gurobi'}
            'manual',                       ... % NETWORK_SOURCE:       Source of network traces, options: {'manual','from_local_file','from_local_folder'}
            'instances/weight/off_random_m1_c5/off_random_m1_c5_in001.txt', ... % input_path:   path to the instance file in local
            'synthetic',                    ... % trace_type:           Type of network traces, options: {'synthetic','facebook'}
            1,                              ... % n_iters:              Nb of iterations
            1,                            ... % n_machines:           Nb of machines
            5,                            ... % n_coflows:            Nb of coflows
            [1, 100],                       ... % FLOW_RANGE:           Range of nb of flow per coflow (for facebook traces only)
            lambda,                              ... % ARRIVAL_RATE:         Poisson arrival rate (lambda)
            '',                             ... % batch_dist:           Batch distribution: {'', 'Uniform'}
            [1-p2, p2],                     ... % PRIO_PROBAS:          Priority classes
            [1, 2],                         ... % PRIO_WEIGHTS:         Priority weights
            [1, 2],                         ... % DEADLINE_RANGE:       Deadline range [a,b] of coflow
            0.6                             ... % CLASS_ONE_PROBA:      Probability of selecting Class-1 coflows, default: 0.6
        );

    end
end


% '+Data/fb/fb_coflows_raw.mat'





%{
mod_names = {'dcoflow_dp'};     % set of algorithms to run

% Full list:
% mod_names = {'dcoflow_min_all'; 'dcoflow_min_negative'; 'dcoflow_min_congested';...
%              'w_dcoflow_min_all'; 'w_dcoflow_min_negative'; 'w_dcoflow_min_congested';...
%              'dcoflow_dp'; 'dcoflow_mh'; 'sincronia'; 'cs_mha'; 'cs_dp';... 
%              'varys'; 'CdsOptim'; 'CdsRelax'; 'w_CdsOptim'; 'w_CdsRelax'};


RUN_SIMULATIONS = true;         % set false to generate instances only
seed_id = 1;                    % randomness seed
instance_path = 'instances/weight/';  % path to save instances
result_table_path = 'results/';         % path to save the result file

% For facebook generator 
csv_out = '+Data/tmp/fb_extract.csv';       % path to save the csv file                                                                   
fb_raw  = '+Data/fb/fb_coflows_raw.mat';    % path to read the raw facebook data 

lp_solver = 'gurobi';   % LP solver, options: {'cplexmilp', 'intlinprog', 'gurobi'}

% Choose how to generate instances, options: {'manual','from_local_file','from_local_folder'}
NETWORK_SOURCE = 'manual';

% Path to the local file or folder (not important when NETWORK_SOURCE is 'manual')
input_path = 'instances/weight/off_random_m1_c5/off_random_m1_c5_in001.txt'; 
% input_path = 'instances/weight/off_synthetic_m1_c5/';

% Parameters for manual generator

trace_type  = 'synthetic';     % options: {'synthetic','facebook'}
n_iters     = 100;             % nb of iterations
n_machines  = 1;               % nb of machines
n_coflows   = 5;               % nb of coflows

FLOW_RANGE = [1, n_machines];    % range of nb of flow per coflow (for facebook traces only)

% Priority classes and weights
PRIO_PROBAS      = [0.7, 0.3]; 
PRIO_WEIGHTS     = [1, 2]; 

% Modify deadline range [a,b] of coflow
DEADLINE_RANGE  = [1, 2]; % [a,b]

% Probability of selecting Class-1 coflows (default: 0.6)
CLASS_ONE_PROBA = 0.6;


%% Run
wrapperOffline(mod_names, ...
                RUN_SIMULATIONS, ...
                seed_id, ...
                instance_path, ...
                result_table_path, ...
                csv_out, ...                                                                 
                fb_raw, ...
                lp_solver, ...
                NETWORK_SOURCE, ...
                input_path, ...
                trace_type, ...
                n_iters, ...
                n_machines, ...
                n_coflows, ...
                FLOW_RANGE, ...
                PRIO_PROBAS, ...
                PRIO_WEIGHTS, ...
                DEADLINE_RANGE,...
                CLASS_ONE_PROBA...
);
%}

















