clc
clear all;

global params;

trace_type = 'synthetic';           % type of network traces, options: {'synthetic','facebook'}

inputs.scenario_onoff = 'offline';
inputs.ARRIVAL_RATE = 0;            % poisson arrival rate (for online simulation only)
inputs.FLOW_RANGE = [1,10];         % range of nb of flows (for Facebook traces only)
inputs.CLASS_ONE_PROBA = 0.6;       % probability to decide coflow type, default: [0.6, 0.4]
inputs.PRIO_CLASS_NUM = 2;          % nb of priority classes
inputs.PRIO_PROBAS = [0.2, 0.8];    % probabilities of choosing priority class for coflows
inputs.PRIO_WEIGHTS = [1, 2];       % weight associated to each priority class 
inputs.DEADLINE_RANGE = [1, 2];     % Deadline range [a,b] of coflow

params.base_path        = '';
params.instance_path    = 'instances/';


n_iters = 100;
n_machines = 10;
n_coflows = 100;

params.fixNumCoflowsPerClass = [60, 40]; % 60 of class 1 and 40 of class 2


for iter = 1:n_iters 
    fprintf('%d-', iter);
    if mod(iter, 50) == 0; fprintf('\n'); end
    if n_iters < 50 && iter == n_iters; fprintf('\n'); end
    
    [fabric, coflows] = utils.generateTraces(trace_type, inputs, n_machines, n_coflows);

    n_links    = fabric.numFabricPorts;     % nb of fabric ports (ingress+egress)  
    n_machines = n_links/2;                 % nb of machines
    n_coflows  = length(coflows);           % nb of coflows

    % Reset coflow id
    for i = 1:n_coflows
        coflows(i).id = i;
    end
    
    rnd_vols = normrnd(1.5, 0.1, [1,params.fixNumCoflowsPerClass(1)]);
    k = 1;
    for c = coflows
        switch c.coflowClass
            case 1
                % DL of class-1 coflows: [1, 3]*CCT0_max_of_class_1
                % a = 1 * cct1_max;
                % b = 3 * cct1_max;
                % tmp = a + rand(1)*(b-a);    
                c.deadline = 15;
                
                for f = c.flows
                   f.volume = rnd_vols(k);
                    k = k + 1;
                end
            case 2
                % DL of class-2 coflows: [1, n2]*CCT0_max_of_class_2
                % a = 1 * c.i_CCT_initial;
                % b = n_coflows_per_class(2) * cct2_max;
                % tmp = a + rand(1)*(b-a); 
                c.deadline = 20;
        end
        %c.deadline = round(c.arrival + tmp, 5);
        %c.deadline = 33;
    end
    
    % Save generated instance
    config_name = strcat('off_', trace_type, ...
        '_m', num2str(n_machines),'_c', num2str(n_coflows), '_p', num2str(10*inputs.PRIO_PROBAS(2)));
    if length(unique(inputs.PRIO_WEIGHTS)) > 1 % coflows have weights
        config_name = strcat('w_', config_name);
    end  
    dir_path = strcat(params.base_path, params.instance_path, config_name);
    fname = strcat(dir_path, '/', config_name, '_in', num2str(iter, '%03d'), '.txt');

    % Create folder
    if ~exist(dir_path, 'dir'); mkdir(dir_path); end
    
    % Export
    % utils.fromTracesToText(trace_type, fabric, coflows, fname);
    fid = fopen(fname,'w');

    trace_ids = struct('synthetic', 0, 'facebook', 1); % 0 if synthetic and 1 if facebook trace
    fprintf(fid, '%d\n', trace_ids.(trace_type));
    fprintf(fid, '%d\n\n', n_coflows);

    for c = coflows
                
        % Note: print coflowClass instead of weight
        % fprintf(fid, '%d %d %.3f %.5f %d\n', c.id, c.weight, c.arrival, c.deadline, c.numFlows);
        fprintf(fid, '%d %d %.3f %.5f %d\n', c.id, c.coflowClass, c.arrival, c.deadline, c.numFlows);
        for f = c.flows
           fprintf(fid, '%d%d %.5f 2 %d %d\n', c.id, f.id, f.volume, f.links(1), f.links(2)); 
        end
        fprintf(fid, '\n');
    end

    portCapacity = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
    portCapacity = [portCapacity.linkCapacity];

    fprintf(fid, '%d\n', n_links);
    for i = 1:n_links
       fprintf(fid, '%d %d\n', i, portCapacity(i)); 
    end

    fclose(fid);


end



%{
%% Modification

c1 = coflows([coflows.coflowClass] == 1);
c2 = coflows([coflows.coflowClass] == 2);
cct1_max = max([c1.i_CCT_initial]);
cct2_max = max([c2.i_CCT_initial]);

% Nb of coflows in each volume-class
n_coflows_per_class = [sum([coflows.coflowClass]==1), sum([coflows.coflowClass]==2)];

for c = coflows
    switch c.coflowClass
        case 1
            % DL of class-1 coflows: [1, 3]*CCT0_max_of_class_1
            % a = 1 * cct1_max;
            % b = 3 * cct1_max;
            % tmp = a + rand(1)*(b-a);    
            c.deadline = 15;
        case 2
            % DL of class-2 coflows: [1, n2]*CCT0_max_of_class_2
            % a = 1 * c.i_CCT_initial;
            % b = n_coflows_per_class(2) * cct2_max;
            % tmp = a + rand(1)*(b-a); 
            c.deadline = 20;
    end
    %c.deadline = round(c.arrival + tmp, 5);
    %c.deadline = 33;
end


for iter = 1:n_iters
   
    % Save generated instance
    config_name = strcat('off_', trace_type, ...
        '_m', num2str(n_machines),'_c', num2str(n_coflows), '_p', num2str(10*inputs.PRIO_PROBAS(2)));
    if length(unique(inputs.PRIO_WEIGHTS)) > 1 % coflows have weights
        config_name = strcat('w_', config_name);
    end  
    dir_path = strcat(params.base_path, params.instance_path, config_name);
    fname = strcat(dir_path, '/', config_name, '_in', num2str(iter, '%03d'), '.txt');

    % Create folder
    if ~exist(dir_path, 'dir'); mkdir(dir_path); end
    
    % Export
    % utils.fromTracesToText(trace_type, fabric, coflows, fname);
    fid = fopen(fname,'w');

    trace_ids = struct('synthetic', 0, 'facebook', 1); % 0 if synthetic and 1 if facebook trace
    fprintf(fid, '%d\n', trace_ids.(trace_type));
    fprintf(fid, '%d\n\n', n_coflows);

    for c = coflows
        
        % Modify volume of class-2 coflows: instance #N is multiplied by N/n_iters
        SCALE = 1;
        if c.coflowClass == 2 
            SCALE = iter/n_iters;
        end
        
        % Note: print coflowClass instead of weight
        % fprintf(fid, '%d %d %.3f %.5f %d\n', c.id, c.weight, c.arrival, c.deadline, c.numFlows);
        fprintf(fid, '%d %d %.3f %.5f %d\n', c.id, c.coflowClass, c.arrival, c.deadline, c.numFlows);
        for f = c.flows
           fprintf(fid, '%d%d %.5f 2 %d %d\n', c.id, f.id, SCALE*f.volume, f.links(1), f.links(2)); 
        end
        fprintf(fid, '\n');
    end

    portCapacity = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
    portCapacity = [portCapacity.linkCapacity];

    fprintf(fid, '%d\n', n_links);
    for i = 1:n_links
       fprintf(fid, '%d %d\n', i, portCapacity(i)); 
    end

    fclose(fid);

end
%}
