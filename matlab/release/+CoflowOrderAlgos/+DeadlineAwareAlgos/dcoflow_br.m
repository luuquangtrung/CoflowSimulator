% Parameters:
% - fabric: the Fabric ojbect representing the network
% - coflows: an array of Coflow objects within the fabric

% Quang-Trung Luu, LIA & LAAS
% Modified by Cedric Richier on 2022.03.02, LIA
% (c) LIA-LAAS, 2022



function outputs = dcoflow_br(fabric, coflows)
% Implementation of DCoflow algorithm with the combination of a modified 
% MH algotithm and the PSI metric when preselecting coflows to reject. 
% Selection of such coflows relies on a metric that takes into account 
% impact of coflows over all the links

%method = ocs.DCoflow_method;
method = 'heu_v2_min_sum_negative';
outputs.method = method;
% time unit expressed in number of seconds
%time_unit = ocs.sim_clock.time_unit;
% time_unit = 1e-3;


%% Initializations:
% Number of links
n_links = fabric.numFabricPorts;

% Capacity of each link expressed in number of volume units per second
tmp = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
Bw = [tmp.linkCapacity];

% Number of coflows
n_coflows = length(coflows);

% re-indexing coflows from one to the number of coflows in the system:
original_ids = [coflows.id];
ID_list = original_ids;

% Deadline of coflows expressed in remaining number of seconds (can be
% negative in case of late deadline)
%deadlines = round(([coflows.deadline]-ocs.sim_clock.time)*time_unit,5);
%deadlines = [coflows.deadline]*time_unit;
deadlines = [coflows.deadline];

% Store deadlines sorted in initial order
deadlines_ini = deadlines;

% sorting deadlines according to e.d.d (early due date):
[deadlines,edd_ids] = sort(deadlines);

% working with a vector of coflows sorted in e.d.d order:
edd_coflows = coflows(edd_ids);

% re-indexing sorted coflows from 1 to the number of coflows
for i = 1:length(edd_coflows)
    edd_coflows(i).id = i;
end

% Unscheduled coflows IDs:
%unsch_coflow_ids = ID_list; % S = [n]

% Processing time of each coflow on each link:
P_ini = zeros(n_links, n_coflows);

% Links used by each coflow:
L_K_origin = zeros(n_links,n_coflows);

% Compute P_ini and L_K_origin
for c= edd_coflows
    P_ini(:,c.id) = (c.indicator*c.getFlowsVolume')./Bw';
    L_K_origin(:,c.id) = P_ini(:,c.id)>0;
end

P = P_ini; % keep track of P_ini

% Scheduling order
order = zeros(1,n_coflows);

outputs.P_ini = P_ini;
outputs.bottleneck = zeros(1, n_coflows);

% number of remaining iterations
k = n_coflows;
%order_star = []; % keep track of rejected coflows
%last_ok = []; % coflows in the IF of the algorithm


%=================================================================================
% PART 1: COFLOW ORDERING 
%=================================================================================

while k
    
    % Find the most bottlenecked links:
    cumulP = sum(P,2);
    b_candidates = find(cumulP == max(cumulP));
    
    % Randomly pick one such link:
    r_ind = randi(length(b_candidates));
    b = b_candidates(r_ind);
    
    % Coflows that use bottleneck
    Sb = P(b,:) > 0; % coflows using b (S_b)
    % determine L_b, the set of links used by coflows in C_b:
    %L_b = sum(L_K(:,Sb),2) & ones(n_links,1);
    
    % Coflows that have sum_{j in S_b} p_{jb} Vb/Bb <= DL_j
    % (any coflow j that can finish before deadline when scheduled last)
    dl_feasible = deadlines >= cumulP(b);
    set_idx     = Sb & dl_feasible;
    
    if sum(set_idx)
        
        % Take only the coflow with largest deadline in set_idx
        idx_candidates = find((deadlines == max(deadlines(set_idx))) & set_idx);
        
        % randomly pick one candidate
        r_ind = randi(length(idx_candidates));
        j_star = idx_candidates(r_ind);
        
        % Schedule j_star last
        order(k) = j_star;

        % Remove j_star from set of unscheduled coflows
        %unsch_coflow_ids = setdiff(unsch_coflow_ids, j_star); 
        
        % Set demand of last scheduled coflow to zero
        P(:, j_star) = 0;
        
    else
        % determine which coflows are candidates to be rejected on
        % bottleneck link b: Moore Hodgson modified
        
        %%%%%%%%%%%%%%%% MOORE HODGSON MODIFIED OVER LINK B %%%%%%%%
        %%% Procedure needs matrix P, link b, and set of links L_b
        %%% Procedure returns the set of ids that are rejected by the algo
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        
        t_P = P;
        MH_set = CoflowOrderAlgos.DeadlineAwareAlgos.BR(t_P,b,deadlines);
        
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        %%%%% END MH_modified %%%%%%%%%%%%%
        %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
        
        % x_star = argmin psi_{x}
        %%%%%%%%%%%%%% Compute PSI %%%%%%%%%%%%%
        psi = inf(1,n_coflows);
        % Loop over active coflows over link b
        for c_idx = 1:n_coflows
            if MH_set(c_idx)
                c = edd_coflows(c_idx);
                P_c = P(:, c_idx); % column of coflow c_idx in matrix P
                L_c = sum(c.indicator,2) > 0; % links used by coflow c
                psi_c_all = P_c(L_c).* ...
                    (deadlines(c_idx) - cumulP(L_c));
                
                if strcmp(method, 'heu_v2_min_link')
                    psi_c_row = min(psi_c_all);     % take directly the minimum element of each row
                    
                elseif strcmp(method, 'heu_v2_min_sum_negative')
                    psi_c_all(psi_c_all > 0) = 0;   % only summing negative elements
                    psi_c_row = sum(psi_c_all);
                    
                elseif strcmp(method, 'heu_v2_min_sum_congested')
                    % Check if links used by coflow c are congested ~bottleneck
                    is_congested = cumulP(L_c) >= 0.7*cumulP(b);
                    psi_c_row = psi_c_all(is_congested);
                    psi_c_row = sum(psi_c_row);
                end
                
                psi(c_idx) = psi_c_row;
                % TEST with weights (2022.27.01)
                %psi(c_idx) = c.weight * psi_c_row;
            end
        end
        %%%%%%%%%%%%%% END PSI computation $$$$$$$$$$$$$$
        
        % Select coflow x_star to reject
        x_candidates_idx = find((psi == min(psi)) & Sb);
        
        x_star_idx = x_candidates_idx(1); % take the first in x_star (update 07/10/2021)
        
        order(k) = x_star_idx;

        % Remove x_star from the set of unscheduled coflows
        %unsch_coflow_ids = setdiff(unsch_coflow_ids, order(k));
        
        % Set demand of last scheduled (removed) coflow to zero
        P(:, x_star_idx) = 0;
        
    end
    
    % decrement the number of iterations
    k = k - 1;
    
end % end while 

%order = edd_ids(order);
% Here, order has to be expressed with respect to original ids and original
% order of initial coflows array
% -> then, original ids in coflows array has to be restored, before
% the next computing bloc

% First: order related to edd order:
order = ID_list(edd_ids(order));

% Then re-indexing coflows as original ids:
for k = 1:length(coflows)
    coflows(k).id = ID_list(k);
end

% Finaly, sort deadlines in initial order
deadlines = deadlines_ini;

outputs.ini_order = order;
[~,ini_order_idx] = ismember(order,ID_list);
outputs.ini_deadlines = deadlines;

%=================================================================================
% PART 2: REMOVE LATE COFLOWS FROM THE ORDER 
%=================================================================================

% Initial guess, with only CCTs, without backtracking
ini_ccts = utils.evalCCTfromOrder(fabric, coflows, order);
ini_zn = (ini_ccts <= deadlines(ini_order_idx));
ini_nac = sum(ini_zn);           
ini_order_star = order(~ ini_zn); % sigma^star: coflows that do not meet their deadlines
%ini_order_star = intersect(order,ID_list(~ini_zn),'stable');
order_star = ini_order_star;
%pred_rejects = [];  % final sigma^star
pred_rejects = zeros(1,n_coflows); % final sigma^star
k_pred_rejects = 0;

% Backtrack to remove rejected coflows from the order
while ~isempty(order_star)
    kstar = order_star(1);              % first coflow in sigma^star
    kstar_pos = find(order == kstar);    % position of k^star in sigma

    % Calculate the CCT of sigma(k^star)
    temp = utils.evalCCTfromOrder(fabric, coflows, order(1:kstar_pos));
    kstar_idx = ID_list == kstar; % index of kstar in coflows array
    kstar_cct = temp(kstar_pos); % note: the indexes in temp are the same as in order
    %kstar_deadline = coflows(kstar_idx).deadline;
    kstar_deadline = deadlines(kstar_idx);

    %fprintf("c%d: cct = %.4f\n", kstar, kstar_cct);

    if kstar_cct > kstar_deadline
        % Remove k^star from sigma
        order(kstar_pos) = []; 
        %pred_rejects = [pred_rejects, kstar];
        k_pred_rejects = k_pred_rejects+1;
        pred_rejects(k_pred_rejects) = kstar;
    end
    % Remove k^star from sigma^star
    order_star(1) = []; 
end   


% Save
[~,order_idx] = ismember(order,ID_list);
%outputs.ini_ccts = ini_ccts(ini_order_idx);
outputs.ini_ccts = ini_ccts;
outputs.deadlines = deadlines(order_idx);
outputs.ini_zn = ini_zn;
outputs.ini_nac = ini_nac;           
outputs.ini_order_star = ini_order_star; % sigma^star: coflows that do not meet their deadlines
outputs.order_star = order_star;
outputs.pred_rejects = pred_rejects(pred_rejects>0);

% Final predicted results
outputs.pred_zn      = ~ismember(outputs.ini_order, outputs.pred_rejects);
outputs.pred_accepts = outputs.ini_order(outputs.pred_zn);
outputs.pred_ccts    = outputs.ini_ccts(outputs.pred_zn); % predicted ccts (of only accepted coflows)
outputs.pred_nac     = length(order);
outputs.order 		 = order; % final scheduling order

end