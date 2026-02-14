function sigma_order = LWPTBL_algo_v7(fabric,coflows,varargin)

% LAST MODIFIED 2021/03/22

% ordering algorithm: Longest Weighted Processing Time on Bottleneck Last

% Returns the coflow IDs sorted by descending priority given by the LWPTBL
% algorithm

% Parameters:
% - fabric: the Fabric ojbect representing the network
% - coflows: an array of Coflow objects within the fabric
% - alpha (optional): value of parameter alpha that sets links to consider
%   during a given step of the algorithm. If the charge of the bottleneck
%   in a given step is P_mu, then the links l to consider must verify P_l
%   >= alpha*P_mu
% - beta (optional): value of parameter beta that sets links to consider
%   during a given step of the algorithm. If the charge of the heaviest
%   flow on a link l is P_l* in a given step, then l is in L_k for a coflow
%   k if P_l_k >= beta x P_l*

% Cedric Richier, LIA
% (c) LIA, 2021


%% Manage inputs
% Parameter alpha for alpha-charged links, i.e: l | P_l > alpha*P_mu
alpha = 0;
beta = 0;

switch nargin
    case 3
        alpha = varargin{1};
    case 4
        alpha = varargin{1};
        beta = varargin{2};
end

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

% Links used by each coflow:
L_K_origin = zeros(n_links,n_coflows);

% Compute P and L_ks:
for c = coflows
    P(:,c.id) = (c.indicator*c.getFlowsVolume')./Bw';
    L_K_origin(:,c.id) = P(:,c.id)>0;
end

% Update L_K for links used by a single coflow:
L_K = L_K_origin;
L_K((repmat(sum(L_K,2),1,n_coflows) == 1)&L_K) = 0;

% Permutation
sigma_order = zeros(1,n_coflows);

% Coflows' weights (initialized to one)
W = ones(1,n_coflows);

% Links' weights per coflow (initialized to one)
Alpha_L_K = ones(n_links,n_coflows);
% Alpha_L_K = P.*P; % alpha_l_k = (P_l_k)^2

% index in permutation = current number of coflows to schedule
n = n_coflows;



%% Main loop: starting by finding the last coflow to schedule
while n
    
    fprintf('\n <strong> Step: %d </strong> \n',n);
    
    if n == n_coflows
        coflowTable = csvread('test_v7.csv',1,0);
    else
        coflowTable(coflowTable(:,2)==sigma_order(n+1)',:)= [];
    end
    
    T = array2table(coflowTable,'VariableNames',{'FlowID','CoflowID','Source','Destination','Volume'});
    fprintf('\n');
    disp(T)
    
    tmp_metrics_mat = nan(n_coflows,n_coflows); % matrix to save all tmp_metric %%%
    G = nan(1,n_coflows);
    F = nan(1,n_coflows);
    
    % Schedule isolated coflows if necessary:
    isolated_ids = unsch_coflow_ids(~sum(L_K(:,unsch_coflow_ids)));
    if ~isempty(isolated_ids)
        for k = isolated_ids
            
            % Set sigma_order
            sigma_order(n) = k;
            
            % Update the set of unsceduled coflows
            unsch_coflow_ids = setdiff(unsch_coflow_ids,sigma_order(n));
            
            % Set demand of last scheduled coflow to zero:
            P(:,sigma_order(n)) = 0;
            
            % Update L_K_origin
            L_K_origin(:,sigma_order(n)) = 0;
            
            % Decrementing n:
            n = n-1;
        end
        continue;
    end
    
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
   
    % Set of links to consider: L_n = all links by default
    L_n = ones(n_links,1);
    
    fprintf('\n Set of links to consider: [');
    fprintf('%g ', L_n);
    fprintf(']\n');
    
    % Find bottlenecks:
    cumulP = sum(P,2);
    P_mu = max(cumulP);
    links_B  = cumulP == P_mu;
   
    fprintf('\n Bottlenecks: [');
    fprintf('%g ', links_B);
    fprintf(']\n');
    
    % Define alpha-charged links for current step:
    L_alpha = cumulP >= alpha*P_mu;
    
    % Initializing L_beta
    L_beta_K = L_K_origin;
    
    % Find heaviest charge for each link:
    P_star = max(P,[],2);
    
    % Set beta-charged 
    for l = 1:n_links
        L_beta_K(l,:) = L_K_origin(l,:)&(P(l,:) >= beta * P_star(l));
    end

    % Initialize values of the metric for each coflow:
    metric = nan(1,n_coflows);

    % compute values of f_l_JN for all l
    
    f_l_JN = (0.5*(sum(P,2).^2 + sum(P.^2,2)))';
    
    %% Find a coflow k* that minimizes the metric:
    
    % Compute values of the metric for each unscheduled coflow:
    uses_bot = zeros(1,n_coflows); % says if a given coflow uses a bottleneck
    for k = unsch_coflow_ids % Choose k* among unscheduled coflows
        uses_bot(k) = sum(L_K_origin(:,k)&links_B); % k* should use one bottleneck
        
        fprintf('\n **************** \n');
        fprintf('\n coflow: %d \n',k);
        fprintf('\n k uses one of the bottlenecks? %d \n',uses_bot(k));
        
        if uses_bot(k)
            % Update set of links L_k for each unscheduled coflow (related to
            % constraints of alpha-charge and beta-charge:
            tmp_metric = nan(1,n_coflows);
            L_k_n = L_K(:,k)&L_alpha&L_beta_K(:,k)&L_n; % Set of links in L_n that are valuable to consider for coflow k
            for kk = unsch_coflow_ids
                if kk ~= k
                    tmp_metric(kk) = W(kk)- sum(W(k)*(P(L_k_n,kk)./P(L_k_n,k)).*...
                        (Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))));
                    if tmp_metric(kk) < 0
                        metric(k) = -Inf; % if one of tmp_metric is negative there is no need to compute the rest %%%
                        tmp_metric = -Inf * ones(1,n_coflows);
                        break;
                    end
                end
            end
            if isnan(metric(k))
                metric(k) = min(tmp_metric);
            end
            tmp_metrics_mat(k,:) = tmp_metric;
        end
        
        fprintf('\n tmp_metric of coflow k: [');
        fprintf('%g ', tmp_metrics_mat(k,:));
        fprintf(']\n');
        
        fprintf('\n metric of coflow k: %d \n',metric(k));
        
        if metric(k) >= 0
            % compute G(K*)
            % G(k) = (f_l_JN(P(:,k)>0) ./ P(P(:,k)>0,k)')*(Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))) * W(k);
            G(k) = (f_l_JN(L_k_n) ./ P(L_k_n,k)')*(Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))) * W(k);
            % compute F(K*,K)
            P_tmp = P;
            P_tmp(:,k) = 0;
            f_l_JN_1 = (0.5*(sum(P_tmp,2).^2 + sum(P_tmp.^2,2)))';
            unsch_coflow_k = unsch_coflow_ids(unsch_coflow_ids ~= k);
            F_k_kk = ones(1,length(unsch_coflow_k));
            for kk = unsch_coflow_k
                L_kk_n = L_K(:,kk)&L_alpha&L_beta_K(:,kk)&L_n;
                F_k_kk(kk-(unsch_coflow_k(1)-1)) = (f_l_JN_1(L_kk_n) ./ P(L_kk_n,kk)')*(Alpha_L_K(L_kk_n,kk)/sum(Alpha_L_K(L_kk_n,kk)))*tmp_metric(kk);
            end
            F(k) = G(k) + sum(F_k_kk);
        end
        
        fprintf('\n F(k*) = %d \n',F(k));
    end
    
    max_metric_value = max(F);
    
    fprintf('\n max. value of F = %d \n', max_metric_value);
    
    %% Ensure non negativity for the max value of the metric
    while max_metric_value < 0
        
        fprintf('\n <strong> Removing links from the list of considered links </strong> \n');
        
         % Find the least utilized links over L_n:
        least_utilized_links = find(cumulP == min(cumulP(cumulP>0&L_n)));
        
        fprintf('\n least utilized links: [');
        fprintf('%g ', least_utilized_links);
        fprintf(']\n');
        
        % Choose one of them at random:
        rand_idx = randi(length(least_utilized_links));
        l_tilda = least_utilized_links(rand_idx);
        
        fprintf('\n link to remove: %d \n', l_tilda);
        
        % Update L_n:
        L_n(l_tilda) = 0;
        
        % Update values of the metric for each unscheduled coflow:
        for k = unsch_coflow_ids % Choose k* among unscheduled coflows
            
            fprintf('\n **************** \n');
            fprintf('\n coflow: %d \n',k);
            fprintf('\n k uses one of the bottlenecks? %d \n',uses_bot(k));
            
            if uses_bot(k) && L_K(l_tilda,k) % Update metric's value only if k uses the removed link                
                tmp_metric = nan(1,n_coflows);
                L_k_n = L_K(:,k)&L_alpha&L_beta_K(:,k)&L_n; % Set of links in L_n that are valuable to consider for coflow k
                for kk = unsch_coflow_ids
                    if kk ~= k
                        tmp_metric(kk) = W(kk)- sum(W(k)*(P(L_k_n,kk)./P(L_k_n,k)).*...
                            (Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))));
                        if tmp_metric(kk) < 0
                            metric(k) = -Inf; % if one of tmp_metric is negative there is no need to compute the rest
                            tmp_metric = -Inf * ones(1,n_coflows);
                            break;
                        end
                    end
                end
                if isnan(metric(k))
                    metric(k) = min(tmp_metric);
                end
                tmp_metrics_mat(k,:) = tmp_metric;
            end
            
            if metric(k) >= 0
                % compute G(K*)
                % G(k) = (f_l_JN(P(:,k)>0) ./ P(P(:,k)>0,k)')*(Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))) * W(k);
                G(k) = (f_l_JN(L_k_n) ./ P(L_k_n,k)')*(Alpha_L_K(L_k_n,k)/sum(Alpha_L_K(L_k_n,k))) * W(k);
                % compute F(K*,K)
                P_tmp = P;
                P_tmp(:,k) = 0;
                f_l_JN_1 = (0.5*(sum(P_tmp,2).^2 + sum(P_tmp.^2,2)))';
                unsch_coflow_k = unsch_coflow_ids(unsch_coflow_ids ~= k);
                F_k_kk = ones(1,length(unsch_coflow_k));
                for kk = unsch_coflow_k
                    L_kk_n = L_K(:,kk)&L_alpha&L_beta_K(:,kk)&L_n;
                    F_k_kk(kk-(unsch_coflow_k(1)-1)) = (f_l_JN_1(L_kk_n) ./ P(L_kk_n,kk)')*(Alpha_L_K(L_kk_n,kk)/sum(Alpha_L_K(L_kk_n,kk)))*tmp_metric(kk);
                end
                F(k) = G(k) + sum(F_k_kk);
            end
        end
        
        max_metric_value = max(F);
        
    end
    
    % Find all candidates for k*:
%     k_star_candidates = find(metric == max_metric_value);
    k_star_candidates = find(F == max_metric_value);
    
    % Randomly select a coflow among the candidates to schedule at position n:
    rand_idx = randi(length(k_star_candidates));
    sigma_order(n) = k_star_candidates(rand_idx);
    
    %% Scale the weights:
    
    % Update the weights of unscheduled coflows
    L_kstar_n = L_K(:,sigma_order(n))&L_alpha&L_beta_K(:,sigma_order(n))&L_n;
    k_star_factor = (W(sigma_order(n))/sum(Alpha_L_K(L_kstar_n,sigma_order(n))))*...
        (Alpha_L_K(L_kstar_n,sigma_order(n))./P(L_kstar_n,sigma_order(n)));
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
    L_K_origin(:,sigma_order(n)) = 0;
    
    % Update L_K for links used by a single coflow:
    L_K((repmat(sum(L_K,2),1,n_coflows) == 1)&L_K) = 0;
    
    % Decrementing n:
    n = n-1;
end

end




