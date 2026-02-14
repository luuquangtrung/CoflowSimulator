%% From mat
% load('.\instances\data_m10_c10.mat');
load('.\instances\data_m10_c20.mat');


%% From txt
% [fabric, coflows] = utils.textToTraces("./instances/off_facebook_m10_c10_in001.txt");


order = algorithms.offline.dcoflow('dcoflow_min_all', fabric, coflows);
cct_result = algorithms.offline.greedy_allocation(fabric, coflows, order);

%% Randomly assign job id to coflows
n_jobs = 4;

job = {};
for j = 1:n_jobs
   job{j} = [];  
end
for c = coflows
    cid = c.id;
    tmp = randi(n_jobs,1);
    c.addParam.job = tmp; % 3 job id: [1,3]
    job{tmp} = [job{tmp}, cid];
end
