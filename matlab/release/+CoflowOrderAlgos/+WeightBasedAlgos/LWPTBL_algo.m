function sigma_order = LWPTBL_algo(fabric,coflows)

% LAST MODIFIED 2021/02/23

% ordering algorithm: Longest Weighted Processing Time on Bottleneck Last
% NOTE: all links have the SAME BANDWIDTH

% Returns the coflow IDs sorted by descending priority given by the LWPTBL
% algorithm

% Parameters:
% - fabric: the Fabric ojbect representing the network
% - coflows: an array of Coflow objects within the fabric

% Cedric Richier, LIA
% (c) LIA, 2021

%% Initializations:
% Number of links
n_links = fabric.numFabricPorts;

% Link capacities (Bandwidth)
tmp = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
Bw = [tmp.linkCapacity];

% Number of coflows
n_coflows = length(coflows);

% Unscheduled coflows IDs:
unsch_coflow_ids = [coflows.id];

% Full rate processing time of each coflow on each link:
P = zeros(n_links, n_coflows);

% Links used by each coflows:
L_K = zeros(n_links,n_coflows);

% Compute P and L_ks:
for c = coflows
    P(:,c.id) = (c.indicator*[c.flows.volume]')./Bw';
    L_K(:,c.id) = P(:,c.id)>0;
end

% Permutation
sigma_order = zeros(1,n_coflows);

% Coflows weights (initialized to one)
W = ones(1,n_coflows);

% Links weights (initialized to one)
Alpha_L = ones(n_links,1);

% index in permutation = current number of coflows to schedule
n = n_coflows;

%% Main loop: starting by finding the last coflow to schedule
while n > 1
    
    % Set of links to consider: L_n = all links by default
    L_n = ones(n_links,1);
    
    % Find bottlenecks:
    cumulP = sum(P,2);
    b_canditates = find(cumulP == max(cumulP));
    
    % Bottleneck vector: says if a link is a bottleneck or not:
    links_B = (1:n_links)';
    links_B = ismember(links_B,b_canditates);
    % Randomly pick one such link:
%     r_ind = randi(length(b_canditates));
%     b = b_canditates(r_ind); 

    %L_ks = zeros(n_links,n_coflows);
    % Initialize values of the metric for each coflows:
    metric = Inf(1,n_coflows);

    %% Find a coflow k* that minimizes the metric:
    
    % Compute values of the metric for each unscheduled coflow:
    uses_bot = zeros(1,n_coflows); % says if a given coflow uses a bottleneck
    for k = unsch_coflow_ids % Choose k* among unscheduled coflows
        %L_ks(:,k) = P(:,k)>0;
        uses_bot(k) = sum(L_K(:,k)&links_B); % k* should use one bottleneck
        if uses_bot(k)
            L_k_n = L_K(:,k)&L_n; % Set of links in L_n that are used by coflow k
            metric(k) = sum(W(k)./P(L_k_n,k).*(Alpha_L(L_k_n)/sum(Alpha_L(L_k_n))));
        end
    end
    
    % Find all candidates for k*:
    k_star_candidates = find(metric == min(metric));
    
    % Check non negativity property for each candidate:
    is_pos = ones(1,length(k_star_candidates));
    updated_k_star_candidates = k_star_candidates;
    for k_star = k_star_candidates
        L_n_kstar = L_K(:,k_star)&L_n;
        k_star_fact = (W(k_star)/sum(Alpha_L(L_n_kstar)))*Alpha_L(L_n_kstar);
        for k = setdiff(unsch_coflow_ids,k_star)
            if W(k) - sum(k_star_fact.*(P(L_n_kstar,k)./P(L_n_kstar,k_star)))<0
                is_pos(k_star) = 0;
                updated_k_star_candidates = setdiff(updated_k_star_candidates,k_star);
                break;
            end
        end
    end
    
    while isempty(updated_k_star_candidates)
        
        % Find the least utilized links over L_n:
        least_utilized_links = find(cumulP == min(cumulP(cumulP>0&L_n)));
        
        % Choose one of them at random:
        rand_idx = randi(length(least_utilized_links));
        l_tilda = least_utilized_links(rand_idx);
        
        % Update L_n:
        L_n(l_tilda) = 0;
        
        % Update values of the metric for each unscheduled coflow:
        for k = unsch_coflow_ids % Choose k* among unscheduled coflows
            if uses_bot(k) && L_K(l_tilda,k) % Update metric's value only if k uses the removed link
                L_k_n = L_K(:,k)&L_n; % Set of links in L_n that are used by coflow k
                metric(k) = sum(W(k)./P(L_k_n,k).*(Alpha_L(L_k_n)/sum(Alpha_L(L_k_n))));
            end
        end
        
        % Find all candidates for k*:
        k_star_candidates = find(metric == min(metric));
        
        % Check non negativity property for each candidate:
        is_pos = ones(1,length(k_star_candidates));
        updated_k_star_candidates = k_star_candidates;
        for k_star = k_star_candidates
            L_n_kstar = L_K(:,k_star)&L_n;
            k_star_fact = (W(k_star)/sum(Alpha_L(L_n_kstar)))*Alpha_L(L_n_kstar);
            for k = setdiff(unsch_coflow_ids,k_star)
                if W(k) - sum(k_star_fact.*(P(L_n_kstar,k)./P(L_n_kstar,k_star)))<0
                    % If non negative property is broken, remove candidate
                    is_pos(k_star) = 0;
                    updated_k_star_candidates = setdiff(updated_k_star_candidates,k_star);
                    break;
                end
            end
        end
        
    end
    
    
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    
    % Randomly select a coflow among the candidates to schedule at position n:
    rand_idx = randi(length(updated_k_star_candidates));
    sigma_order(n) = updated_k_star_candidates(rand_idx);
    
    %% Scale the weights:
    
    L_kstar_n = L_K(:,sigma_order(n))&L_n;
    k_star_factor = (W(sigma_order(n))/sum(Alpha_L(L_kstar_n)))*(Alpha_L(L_kstar_n)./P(L_kstar_n,sigma_order(n)));
    for k = unsch_coflow_ids        
        W(k) = W(k) - sum(P(L_kstar_n,k).*k_star_factor);
    end
    % Update the set of unsceduled coflows
    unsch_coflow_ids = setdiff(unsch_coflow_ids,sigma_order(n));
    
    %% Setting the next iteration:
    
    % Set demand of last scheduled coflow to zero:
    P(:,sigma_order(n)) = 0;
    
    % The last scheduled coflow does not use links anymore:
    L_K(:,sigma_order(n)) = 0;
    
    % Decrementing n:
    n = n-1;
end

%% There is still a last coflow to schedule. This is the coflow with the higher priority:
sigma_order(1) = unsch_coflow_ids(1);

end




