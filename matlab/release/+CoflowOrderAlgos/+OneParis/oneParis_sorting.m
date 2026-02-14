function sorted_idx = oneParis_sorting(fabric,coflows)
% Cedric Richier, LIA
% (c) LIA, 2020

%% Initializations:
% Number of coflows
n_coflows = length(coflows);

% Weights of coflows
weights = [coflows.weight];

% Number of links
n_links = fabric.numFabricPorts;

% Set of scheduled coflows
S=[];

% Link capacities
tmp = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
B = [tmp.linkCapacity];

% Initializing array of completion times in isolation
gammas = zeros(1,n_coflows);

% Computing coflows completion times in isolation with full bandwidth
k = 0;
for c = coflows
    k = k+1;
    gammas(k) = utils.computeGamma(c,c.getFlowsVolume,B);
end

% Initializing the order of coflows
sorted_idx = zeros(1,n_coflows);

% Initialising the final cct of each coflow to zero
final_ccts = zeros(1,n_coflows);

% Initializing as structure to store rates of all flows at each step:
%All_rates_by_step = zeros(sum([coflows.numFlows]),n_coflows);

% Store the number of flows by coflows:
%n_flows_by_coflows = [coflows.numFlows];

% Compute total number of flows
%tot_num_flows = sum(n_flows_by_coflows);

% Array that stores the offset of flows according to their coflows
%index_bases = [0 cumsum(n_flows_by_coflows(1:n_coflows-1))];

% Cell that stores the last scheduled coflow data
last_scheduled_data = cell(1,1);

% Step number
step = 0;

%% General step
%for step = 1:n_coflows
while length(S) < n_coflows
    
    % Incrementing step number
    step = step+1;

    % Array that stores avg_ccts of unscheduled coflows
    %avg_ccts = Inf(1,n_coflows);
    % Array that stores the weighted avg_cct of unshceduled coflows
    w_avg_ccts = Inf(1,n_coflows);
    
    % Multi dimensional structure that stores data to avoid unnecessary
    % computings
    the_memory = cell(n_coflows,1);
    
    % Shadow Scheduling each coflow that is not in S
    %for c = coflows(setdiff([coflows.id],S))
    for c = coflows(~ismember([coflows.id],S))
        
        c_index = find([coflows.id] == c.id);
        % Store c id:
        the_memory{c_index}.c_id = c.id;
        
        % Initialize the array of ccts
        ccts = zeros(1,n_coflows);
        
        % Initialize the array of weighted ccts
        w_ccts = zeros(1,n_coflows);

        % Fill the array of ccts with already scheduled coflows if step > 1
        if step > 1
            all_scheduled_indexes = find(final_ccts);
            ccts(all_scheduled_indexes) = final_ccts(all_scheduled_indexes);
            w_ccts(all_scheduled_indexes) = weights(all_scheduled_indexes)...
                .*ccts(all_scheduled_indexes);            
            % Find CCT of coflow c in last scheduled data
            ccts(c_index) = last_scheduled_data{1}.all_ccts(c_index);
        else
            ccts(c_index) = gammas(c_index);
        end
        w_ccts(c_index) = weights(c_index)*ccts(c_index);
            
%        full_indicator = [coflows.indicator];
        
        % Store cct in memory:
        the_memory{c_index}.cct_c = ccts(c_index);
        
%         % Initialize data structure that stores data for each c1 != c
%         the_memory{c.id}.c1_data = cell(n_coflows,1);
        
        %for c1 = coflows(setdiff([coflows.id],union(S, c.id)))
        for c1 = coflows(~ismember([coflows.id],union(S,c.id)))
            
            % Get c1 index in the coflow array
            c1_index = find([coflows.id] == c1.id);
            
            % Store idexes of scheduled coflows
            if step == 1
                scheduled_idx = [c.id,c1.id];
            else
                scheduled_idx = union(S,[c.id,c1.id]);
            end
            
%             % Compute range for flows of scheduled coflows
%             range = [];            
%             for idx = scheduled_idx
%                 range = union(range,index_bases(idx)+1:index_bases(idx)+coflows(idx).numFlows);
%             end       
%             
%             % Indicator for the agregated coflow of scheduled coflows
%             shadow_indicator = full_indicator;
%             shadow_indicator(:,setdiff((1:tot_num_flows),range)) = 0;
            
            % Compute the demand per link of scheduled coflows:
            D = zeros(n_links, n_coflows);
            for idx = scheduled_idx
                cc_index = find([coflows.id] == idx);
                cc = coflows(cc_index);
                D(:,cc_index) = (cc.indicator*[cc.getFlowsVolume]')./B(:);
            end
            
            % Set the demand of all scheduled coflows to zero on links 
            % not used by c1, and divide by capacity of links otherwise
            for l = 1:n_links
                if ~D(l,c1_index)
                    D(l,:) = 0;
%                 else
%                     D(l,:) = D(l,:)./B(l);
                end
            end
            
            % Compute cct of c1
            ccts(c1_index) = max(sum(D,2));
            %% Major update: 2021/01/11
            ccts(c1_index) = ccts(c1_index)+ccts(c_index);
            %% Test weighted ccts
            w_ccts(c1_index) = c1.weight*ccts(c1_index)+c.weight*ccts(c_index);
                     
        end
        
        % Store the avg_cct when c is scheduled
        %avg_ccts(c_index) = sum(ccts);
        % Store the weighted avg_cct when c is scheduled
        w_avg_ccts(c_index) = sum(w_ccts);
        %% Major update: 2021/01/11
        if(sum(ccts>0) > 1)
            %avg_ccts(c_index) = avg_ccts(c_index)-ccts(c_index);
            w_avg_ccts(c_index) = w_avg_ccts(c_index)-w_ccts(c_index);
        end
        
        % Store the ccts of all coflows if c is scheduled in current step
        cct_c = ccts(c_index);
        the_memory{c_index}.all_ccts = ccts-cct_c;
        the_memory{c_index}.all_ccts(c_index) = cct_c;
        
    end
    
    %% Randomly select one of the best coflows to schedule in current step
    %min_indexes = find(avg_ccts == min(avg_ccts)); % avg ccts
    min_indexes = find(w_avg_ccts == min(w_avg_ccts)); % weighted avg ccts
    r_ind = randi(length(min_indexes));
    c_ind = min_indexes(r_ind);
    c_id  = coflows(c_ind).id;
    
    % Update the order of scheduled coflows:
    sorted_idx(step) = c_id;
    
    % Update the set of scheduled coflows
    S = union(S,c_id);
        
    % Store the cct of the last scheduled coflow:
    final_ccts(c_ind) = the_memory{c_ind}.cct_c;
    
    % Keep traces of last scheduled coflow
    last_scheduled_data{1} = the_memory{c_ind};
    
end

end