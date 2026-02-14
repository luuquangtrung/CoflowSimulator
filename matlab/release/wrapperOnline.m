%{
command:
nohup /usr/local/matlab/bin/matlab -nodisplay -nosplash -nodesktop -r \
"run('/home/qtluu/Downloads/workspace/coflow_2022_02_07/wrapperOlivier.m');exit;" > \
/home/qtluu/Downloads/workspace/coflow_2022_02_07/+ResourceAllocationAlgos/+Trung/ifip/avignon.out &

nohup /usr/local/matlab/bin/matlab -nodisplay -nosplash -nodesktop -r \
"run('/home/qtluu/Downloads/workspace/coflow_2020_02_07/wrapperOlivier.m');exit;" > \
/home/qtluu/Downloads/workspace/coflow_2020_02_07/avignon.out &
%}


function wrapperOnline(...
                        mod_names, ...
                        RUN_SIMULATIONS, ...
                        seed_id, ...
                        instance_path, ...
                        export_recap_table, ...
                        result_table_path, ...
                        change_table_name, ...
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
                        ARRIVAL_RATE, ...
                        batch_dist, ...
                        PRIO_PROBAS, ...
                        PRIO_WEIGHTS, ...
                        DEADLINE_RANGE,...
                        CLASS_ONE_PROBA...
)

% Convert char to number just in case
if ischar(RUN_SIMULATIONS)
    mod_names           = textscan(mod_names, '%s', 'Delimiter', ';');
    mod_names           = mod_names{1};
    RUN_SIMULATIONS     = str2num(RUN_SIMULATIONS);
    seed_id             = str2num(seed_id);
    n_iters             = str2num(n_iters);
    n_machines          = str2num(n_machines);
    n_coflows           = str2num(n_coflows);
    FLOW_RANGE          = str2num(FLOW_RANGE);
    ARRIVAL_RATE        = str2num(ARRIVAL_RATE);
    PRIO_PROBAS         = str2num(PRIO_PROBAS);
    PRIO_WEIGHTS        = str2num(PRIO_WEIGHTS);
    DEADLINE_RANGE      = str2num(DEADLINE_RANGE);
    CLASS_ONE_PROBA     = str2num(CLASS_ONE_PROBA);
end

inputs.change_table_name = ~isempty(change_table_name);
inputs.new_table_name = change_table_name;

% clc
% clear all

%============================================================
% Select methods to run
%============================================================

% No weight: dcoflow, dcoflow_mh
% Weighted: dcoflow_dp, wdcoflow


% mod_names = {'dcoflow_min_all'; 'dcoflow_min_negative'; 'dcoflow_min_congested';...
%              'w_dcoflow_min_all'; 'w_dcoflow_min_negative'; 'w_dcoflow_min_congested';...
%              'dcoflow_dp'; 'dcoflow_mh'; 'sincronia'; 'cs_mha'; 'cs_dp';
%              'varys'; 'CdsOptim'; 'CdsRelax'; 'w_CdsOptim'; 'w_CdsRelax'};     
          
% mod_names = {'dcoflow_min_negative'; 'dcoflow_min_congested';...
%              'w_dcoflow_min_negative'; 'w_dcoflow_min_congested';...
%              'dcoflow_dp'; 'dcoflow_mh'; 'sincronia'; 'cs_mha'; 'varys'}; 
          
% mod_names = {'cs_mha'; 'dcoflow_min_negative'; 'dcoflow_min_congested';
%              'sincronia'; 'varys'};  

% mod_names = {'dcoflow_min_negative'; 'cs_mha'}; 
% mod_names = {'dcoflow_dp'};
% mod_names = {'dcoflow_min_negative'; 'dcoflow_mh';'dcoflow_br'};
% mod_names = {'cs_mha'};
% mod_names = {'cs_dp'};


fprintf(strcat(datestr(datetime(now,'ConvertFrom','datenum')), '\n')); % current time instant
fprintf('* RUN_SIMULATIONS is currently set to %d\n', RUN_SIMULATIONS);

%============================================================
% GLOBAL PARAMETERS
%============================================================

global params;

params.RUN_SIMULATIONS = RUN_SIMULATIONS; % set false to generate instances only

params.fix_randomness = true;   % fix the random seed 
params.seed_id = seed_id;       % random seed id

params.debug_mode                   = false;    % export detailed simulation info to log.txt
params.export_comparison_results    = false;    % export results for comparison
params.export_network_as_text       = ~params.RUN_SIMULATIONS; % export network instance as txt
params.build_recap_table            = true;     % export the summarized result table
params.export_recap_table           = export_recap_table;    % export the summarized result table

% Paths
params.base_path        = '';
params.debug_path       = 'logs/log.txt';
params.instance_path    = instance_path;     %'instances/weight/'; % path to save instances
params.table_path       = result_table_path; %'results/';          % directory to save the summarized table

% Necessary files for facebook trace generator 
params.csv_out = csv_out; %strcat(params.base_path, '+Data/tmp/fb_extract.csv');                                                                      
params.fb_raw  = fb_raw;  %strcat(params.base_path, '+Data/fb/fb_coflows_raw.mat'); 

% Select LP solver
params.solver = lp_solver; %'gurobi'; % options: {'cplexmilp', 'intlinprog', 'gurobi'}

% Solver paths
% addpath('C:\Program
% Files\IBM\ILOG\CPLEX_Studio1210\cplex\matlab\x64_win64'); %cplex@thinkpad
% addpath('/home/qtluu/Downloads/workspace/install/gurobi950/linux64/matlab/'); %gurobi@laas
% addpath('C:\gurobi950\win64\matlab\'); % gurobi@thinkpad

% addpath('D:\Workspace\Installed\IBM\ILOG\CPLEX_Enterprise_Server1210\CPLEX_Studio\cplex\matlab\x64_win64'); %cplex@elitebook
% addpath('D:\Workspace\Installed\gurobi950\win64\matlab'); % gurobi@elitebook

%============================================================
% INPUT PARAMETERS
%============================================================

% Choose how to generate instances. Options: {'manual','from_local_file','from_local_folder'}
inputs.NETWORK_SOURCE = NETWORK_SOURCE; %'from_local_folder'; 


switch inputs.NETWORK_SOURCE
    
    % Use a single instance from local
    case 'from_local_file'
        inputs.local_file_path = input_path; %'instances/weight/off_random_m1_c5/off_random_m1_c5_in001.txt';
        n_iters = 1;
   
    % Use multiple instances from local    
    case 'from_local_folder'
        inputs.local_folder_path = input_path; %'instances/weight/off_synthetic_m1_c5/';
        inputs.local_folder_filenames = dir(fullfile(inputs.local_folder_path, '*.txt')); 
        n_iters = numel(inputs.local_folder_filenames); % count the nb of files in the given local folder
        %n_iters = 5; % access only few files
        
    % Generate the network manually  
    case 'manual'
        trace_type  = trace_type;       % options: {'synthetic','facebook'}
        n_iters     = n_iters;          % nb of iterations
        n_machines  = n_machines;       % nb of machines
        n_coflows   = n_coflows;        % nb of coflows

        inputs.FLOW_RANGE = FLOW_RANGE;     % [1, n_machines]; % range of nb of flow per coflow (for facebook traces only)
        inputs.ARRIVAL_RATE = ARRIVAL_RATE; % poisson arrival rates (for online simulation only)
        inputs.batch_dist = batch_dist;     % batch distribution
        
        % Priority classes and weights
        inputs.PRIO_PROBAS      = PRIO_PROBAS;  %[0.7, 0.3]; 
        inputs.PRIO_WEIGHTS     = PRIO_WEIGHTS; %[1, 2]; 
        inputs.PRIO_CLASS_NUM   = length(inputs.PRIO_PROBAS);

        % Modify deadline range [a,b] of coflow
        inputs.DEADLINE_RANGE = DEADLINE_RANGE;   %[1, 2]; % [a,b]

        % Probability of selecting Class-1 coflows (default: 0.6)
        inputs.CLASS_ONE_PROBA = CLASS_ONE_PROBA; %0.6; 

        %------------------------------------------------------------------
        if params.debug_mode
            fid = fopen(params.debug_path, 'w');
            fprintf(fid, strcat(datestr(datetime(now,'ConvertFrom','datenum')), '\n')); % current time instant
            fprintf(fid, '* use generator: %s\n',                   trace_type);
            fprintf(fid, '* use LP solver: %s\n',                   params.solver);
            fprintf(fid, '* use deadline range: [%d, %d]*CCT0 \n',  inputs.DEADLINE_RANGE(1), inputs.DEADLINE_RANGE(2));
            fprintf(fid, '* use seed: %d\n',                        params.seed_id);
            fprintf(fid, '* use config [%d, %d],',                  n_machines, n_coflows);
            fprintf(fid, ' with flow_range = [%d, %d]\n',           inputs.FLOW_RANGE(1), inputs.FLOW_RANGE(2));
            %fclose(fid); 
            fclose('all');
        end
        %------------------------------------------------------------------
        
end




%============================================================
% ADDITIONAL PARAMETERS 
%============================================================

% runPredictCct: predict accept/reject based on CCT in bottleneck)
% runAllocation: run allocation algorithm after having order

for mm = 1:length(mod_names)
    mod_name = mod_names{mm};
    switch mod_name
        case {'dcoflow_min_all','dcoflow_min_negative','dcoflow_min_congested',...
              'w_dcoflow_min_all','w_dcoflow_min_negative','w_dcoflow_min_congested',...
              'dcoflow_dp','dcoflow_mh','dcoflow_br'}
            inputs.mod_option.(mod_name).runPredictCct = true;
            inputs.mod_option.(mod_name).runAllocation = true;
        case {'sincronia','cs_mha','cs_dp'}
            inputs.mod_option.(mod_name).runPredictCct = false;
            inputs.mod_option.(mod_name).runAllocation = true;
        case {'varys','CdsOptim','CdsRelax','w_CdsOptim','w_CdsRelax'} 
            % varys and maxCds don't need Backtrack and Alloc
            inputs.mod_option.(mod_name).runPredictCct = false;
            inputs.mod_option.(mod_name).runAllocation = false;
    end
end



%======================================== 
% Call main file                        
main_online                            
%========================================




%
% fid = fopen('logs/compare.txt', 'w');
% for iter = 1:n_iters
%     fprintf(fid, '%d\t%.4f\n', iter, Final.variant.(mod_names{1}).wrac(iter)); 
% end

% Compare two files
% visdiff('logs/log_old.txt', 'logs/log.txt')




end

