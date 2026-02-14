function outputs = prioritized_coflows_processing(fabric,coflows,prio_order)
% Computes rates, ccts and average cct of coflows, given a priority 
% ordering, and following a rate allocation strategy based on the one used 
% in OneParis algorithm
%
% Returns outputs containing:
% - avg_cct: the value of the average CCT of all coflows
% - ccts: the array of CCT values for each coflow
% - rates: the tot_nb_flows x nb_timeslot matrix of rates of flows in each
%          timeslot
%
% Parameters:
% - fabric: a Fabric object representing the network
% - coflows: an array of Coflow objects
% - priorities: an array of indexes of coflows sorted in descending
%               priority order
%
% Cedric Richier, LIA
% (c) LIA, 2020

%% Initializations:

% Number of coflows
n_coflows = length(coflows);

% Array of Coflow Completion Times
ccts = zeros(1,n_coflows);

% Link capacities
tmp = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
B = [tmp.linkCapacity];

% Initializing array of completion times in isolation
gammas = zeros(1,n_coflows);

% Computing coflows completion times in isolation with full bandwidth
for c = coflows
    gammas(c.id) = utils.computeGamma(c,c.getFlowsVolume,B);
end

% Initializing a structure to store rates of all flows at each step:
All_rates_by_step = zeros(sum([coflows.numFlows]),n_coflows);

% Store the number of flows by coflows:
n_flows_by_coflows = [coflows.numFlows];

% Array that stores the offset of flows according to their coflows
index_bases = [0 cumsum(n_flows_by_coflows(1:n_coflows-1))];

% Step number
step = 0;

%% Main loop: taking coflows following descendant priorities:
for k = prio_order
    
    % Incrementing step:
    step = step+1;
    
    % Select current coflow
    c = coflows(k);
    
    if step == 1
        %% Special case of first step:
        
        % CCT of c is its ICCT (Isolation Coflow Completion Time)
        ccts(k) = gammas(k);
        
        % Compute syncronized rates of flows for coflow c
        c_sync_f_rates = round(c.getFlowsVolume/gammas(k),6);
        
        % Find range of flows of c in the list of all flows
        index_base = index_bases(k);
        range = index_base+1:index_base+c.numFlows;
        
        % Update the structure that stores the rates of flows by step
        All_rates_by_step(range,1) = c_sync_f_rates(:,:)';
        
    else
        %% General step
        
        % Array of ascendant non zero ccts:
        sorted_ccts = sort(ccts(ccts>0));
        
        % Initializing a matrix of tot_n_flows x number of steps:
        matrix_rates = zeros(sum([coflows.numFlows]),step);
        
        % We know the rates for allready scheduled coflows in previous
        % timeslots (i.e: in step-1 timeslots):
        matrix_rates(:,1:step-1) = All_rates_by_step(:,1:step-1);
        
        %% Computing the available bandwidth in each timeslots:
        Brem = repmat(B,step,1);
        % Note: during current step, Brem is full again, thus equal to B
        Brem(1:step-1,:) = max(Brem(1:step-1,:) - ([coflows.indicator]*matrix_rates(:,1:step-1))',0);
        
        % Set an array to store deltas of ordered ccts up to previous step:
        deltas_ccts = zeros(1,step-1);
        deltas_ccts(1) = sorted_ccts(1);
        if step > 2
            for j = 2:step-1
                deltas_ccts(j) = sorted_ccts(j)-sorted_ccts(j-1);
            end
        end
        
        % Set remaining volume of each flow of c at step 1 (initial step):
        c_f_vol = c.getFlowsVolume;
        c_rem_f_vol = zeros(step,c.numFlows);
        c_rem_f_vol(1,:) = c_f_vol;
        
        % Set activable state of flows of c on each link at initial step
        activable_f = ones(step,c.numFlows);
        for j = 1:c.numFlows
            if sum(~Brem(1,c.flows(j).links')) % no bw available in links used by flow j in first timeslot
                activable_f(1,j) = 0;
            end
        end
        
        % Compute total remaining volume of activable flows of c on each link
        c_tot_act_r_vol = zeros(step,length(B));
        c_tot_act_r_vol(1,:) = (c.indicator*(c_rem_f_vol(1,:).*activable_f(1,:))')';
        
        %% Backfilling allocation to flows of c:
        
        % Initialization of rates
        c_f_rates = zeros(step,c.numFlows);
        
        % Remaining bandwidth for coflow c
        Brem_c = Brem;
        
        % Iniatialization of flow completion times
        fcts = zeros(1,c.numFlows);
        
        % Backfiling allocation
        for s = 1:step
            
            c_f_rates = ResourceAllocationAlgos.OnePARIS_Allocation.backfilling_allocation(c,s,activable_f,...
                c_rem_f_vol,c_tot_act_r_vol,Brem,c_f_rates);
            
            % flow completion times
            for j = 1:c.numFlows
                
                fct_increment = 0;
                
                if c_rem_f_vol(s,j) && activable_f(s,j)  % case of active flow

                    % completion time increment for flow j
                    if s < step
                        if round(c_f_rates(s,j)*deltas_ccts(s)-c_rem_f_vol(s,j),6) >= 0
                            fct_increment = round(c_rem_f_vol(s,j)/c_f_rates(s,j),6);
                        else
                            fct_increment = deltas_ccts(s);
                        end
                    else
                        fct_increment = round(c_rem_f_vol(s,j)/c_f_rates(s,j),6);
                    end
                else % case of inactive flow
                    if c_rem_f_vol(s,j)
                        fct_increment = deltas_ccts(s);
                    end
                end
                
                % Update flow completion time:
                fcts(1,j) = fcts(1,j) + fct_increment;
                
                % Update the remaining bw in timeslot s after
                % allocation
                Brem_c(s,:) = max(Brem(s,:)-(c.indicator*(c_f_rates(s,:))')',0);
                
                % Update activable state of flow j in next step
                if s < step
                    if sum(~Brem(s+1,c.flows(j).links'))
                        activable_f(s+1,j) = 0;
                    end
                end
                
            end
            
            % Compute remaining volume of each flow of coflow c for next
            % timeslot:
            if(s<step)
                c_rem_f_vol(s+1,:) = max(0,round(c_rem_f_vol(s,:)-c_f_rates(s,:)*deltas_ccts(s),6));
                %% TEST ROUNDING PB RESOLUTION
                c_rem_f_vol(s+1,:) = round(c_rem_f_vol(s+1,:),5);
                %  END TEST
                % Compute total remaining volume of activable flows of
                % coflow c on each link for next timeslot:
                c_tot_act_r_vol(s+1,:) = (c.indicator*(c_rem_f_vol(s+1,:).*activable_f(s+1,:))')';
            end
            
        end
        
        %% Compute and store CCT of coflow c:
        
        ccts(k) = round(max(fcts),5);
        
        %% Syncronizing flows of coflow c:
        
        % Initializing syncronized rate of each flow of coflow c in each timeslot
        c_sync_f_rates = zeros(step,c.numFlows);
        
        % Need to sort positive ccts in a 'shadow' vector:
        shadow_ccts = sort(ccts(ccts>0));
        
        % Store the position of c's cct in sorted shadow_ccts:
        % it's the last position of all ccts equal to ccts(k)
        pos_c_cct = find(shadow_ccts == ccts(k),1,'last');
        
        % Store the timeslots in which each flow of c ends:
        c_f_last_ts = zeros(1,c.numFlows);
        for j = 1:c.numFlows
            c_f_last_ts(j) = find(c_f_rates(:,j),1,'last');
        end
        
        % Remind the timeslot in which c ends
        p_max_c = max(c_f_last_ts);
        
        % Synchronization of flows: strategy is uniform among all steps
        % Idea: for each flow j, the upddated rate of rate r_s in each
        %       timeslot s is alpha_j*r_s such that the flow j ends
        %       as close as possible to time ccts(k)
        for j = 1:c.numFlows
            
            % store the timeslot p_j where the flow j ends
            p_j = c_f_last_ts(j);
            
            % compute the cumulative sum of volume of flow j processed
            % in each timeslot until p_max_c
            sum_vol = 0;
            for s = 1:p_max_c
delta = shadow_ccts(s);
                if s == p_max_c
                    delta = ccts(k);
                end
                if s > 1
                    delta = delta-shadow_ccts(s-1);
                end
                if s > p_j % Set virtual rates for timeslots > p_j
                    c_f_rates(s,j) = min(Brem_c(s,c.flows(j).links'));
                    % update Brem_c for this timeslot
                    Brem_c(s,c.flows(j).links') = max(Brem_c(s,c.flows(j).links')-c_f_rates(s,j),0);
                end
                sum_vol = sum_vol + c_f_rates(s,j)*delta;
            end
            
            % compute alpha_j
            alpha_j = round(c_f_vol(j)/sum_vol,6);
            
            % update rates in timeslots 1 -> p_max_c
            c_sync_f_rates(1:p_max_c,j) = alpha_j*c_f_rates(1:p_max_c,j);
            
            % update Brem_c with new rates
            %old_Brem_c = Brem_c(:,c.flows(j).links');
            Brem_c(:,c.flows(j).links') = min(Brem_c(:,c.flows(j).links') + repmat(c_f_rates(:,j)-c_sync_f_rates(:,j),1,2),1);
            %test_carot = sum(sum(Brem_c(:,c.flows(j).links')>1));
            
        end
        
        % Special case of where several coflows end at same time as c
        if p_max_c < pos_c_cct
            for tt = p_max_c+1:pos_c_cct
                c_sync_f_rates(tt,:) = c_sync_f_rates(p_max_c,:);
            end
        end
        
        %% Updating rates in global matrix of rates:

        % For all timeslots < pos_c_cct, the rates of already scheduled 
        % coflows remain the same
        if(pos_c_cct == step) % if c is the last to finish, all the
            % scheduled coflows are already finished in
            % the current timeslot:
            matrix_rates(:,pos_c_cct) = 0;
        else % for j == pos_c_cct, column j is a duplicata of column j+1,
            %and for all timeslots j > pos_c_cct, the column j becomes column j+1
            % We need to push each column one step ahead from column corresponding to place:
            current_column = matrix_rates(:,pos_c_cct);
            for j = pos_c_cct:step-1
                next_column = matrix_rates(:,j+1);
                % replace column j+1 by column j (which is the current column):
                matrix_rates(:,j+1) = current_column;
                % the current column becomes the next one:
                current_column = next_column;
            end
        end
        
        % Special case of already scheduled coflows that finish at same time as c:
        % For such coflows, the rates at timesolot where c finishes are the
        % same as the previous timeslot (here, the length of timeslot is
        % zero). Thus, the values in column 'place' are the same as those
        % in column 'place - 1' for all such coflows:
        for kk=setdiff(find(ccts == ccts(k)),k)
            index_base = index_bases(kk);
            range = index_base+1:index_base+n_flows_by_coflows(kk);
            matrix_rates(range,pos_c_cct) = matrix_rates(range,pos_c_cct-1);
        end
        
        % Rates for coflow c in all timeslots are known (it's c_sync_f_rates)
        % We need to retrieve the correct range for flows of coflow c:
        index_base = index_bases(c.id);
        range = index_base+1:index_base+c.numFlows;
        % Thus the rows corresponding to coflow c becomes:
        matrix_rates(range,:) = c_sync_f_rates(:,:)';
        
        % Update the structure that stores the rates of flows by step
        All_rates_by_step(:,1:step) = matrix_rates;
        
    end    
    
end

 %% Formating and display outputs:
  
 % Compute average cct:
 avg_cct = sum(ccts)/length(coflows);
 
 % Remove useless timeslots (reduction to unique ccts)
 R = ResourceAllocationAlgos.OnePARIS_Allocation.get_ts_to_remove(ccts);
 All_rates_by_step(:,R) = [];
 
 % Set outputs
 outputs.avg_cct = avg_cct;
 outputs.ccts    = ccts;
 outputs.rates   = All_rates_by_step;

end