function MH_set = BR(P,b,deadlines)
%MH_BALARACHID Summary of this function goes here
%   Detailed explanation goes here

% Number of links
n_links = size(P,1);

% All links
links = (1:n_links);

% Indicator matrix of links per coflow:
L_K = P>0;

% Number of coflows
n_coflows = size(P,2);

% Set of final rejected coflows on link b
MH_set = false(1,n_coflows);

% Main loop
while true
    
    % Remaining processing times on bottleneck link b
    P_b = P(b,:);

    % Set of links used by active coflows on b:
    L_b = sum(L_K(:,L_K(b,:)),2) & ones(n_links,1);

    % find the first coflow that does not meet its dl on b:
    cumsum_P_b = cumsum(P_b);
    cumsum_P_b(~P_b) = 0;
    dl_late = cumsum_P_b > deadlines;
    c_b_id = find(dl_late == 1,1);

    % stop the loop if all remaining coflows meet their deadline:
    if isempty(c_b_id)
        break;
    end

    % Store the cumulative processing time of c_b on link b
    cumul_proc_time = cumsum_P_b(c_b_id);

    % compute the scores of coflows c with c_id <= c_b_id
    % Score matrix S
    S = zeros(n_links,n_coflows);
    S(b,(1:c_b_id)) = P_b(1:c_b_id);

    % Compute score
    % iterate over each link in L_b:
    for l = links(L_b)
        if l ~= b
            P_l = P(l,:);
            cumsum_P_l = cumsum(P_l);
            cumsum_P_l(~P_l) = 0;
            dl_late_l = cumsum_P_l>deadlines;
            c_l_id = find(dl_late_l == 1,1);
            if ~isempty(c_l_id)
                S(l,(1:c_b_id)) = P_l(1:c_b_id);
            end
        end
    end
    % The final score is the sum over links
    Score_BalaRachid = sum(S);

    % Select a coflow to reject among the admissible coflows
    min_proc_time = cumul_proc_time - deadlines(c_b_id);
    admissible_set = false(1,n_coflows);
    admissible_set(1:c_b_id) = P_b(1:c_b_id) >= min_proc_time;

    % candidates maximize the score
    c_star_set = find(Score_BalaRachid == max(Score_BalaRachid(admissible_set)) ...
        & admissible_set);

    % Select the last element in c_star_set if multiple choices
    c_star = c_star_set(end);
    MH_set(c_star) = true;

    % Set the processing time of rejected coflow to zero in matrix P
    P(:,c_star) = 0;
    % Remove links used by c_star in L_K:
    L_K(:,c_star) = 0;

end



end

