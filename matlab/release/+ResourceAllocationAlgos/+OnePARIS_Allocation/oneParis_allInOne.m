function output = oneParis_allInOne(fabric,coflows)
% Schedules and allocates rates to a pool of coflows follwing  a 
% 'One-step-ahead Lowest Impact on Average CCT First' heuristic
% Outputs:
% - The final order in which coflows are scheduled
% - The average Coflow Completion Time (CCT)
% - An array filled with the CCT of each coflow
% - A N_f x N_ts matrix filled with rates of N_f flows within N_ts
%   timeslots. Flows are sorted in the ascendant IDs of coflows order, and
%   timeslots are sorted in the ascendant CCTs order
% Inputs:
% - fabric: a Fabric object representing the network in the BigSwitch Model
% - coflows: an array of Coflow objects
%
% Cedric Richier, LIA
% (c) LIA, 2020

utils.displayCoflows(coflows);

%% Initializations
% Number of colfows
n_coflows = length(coflows);

% Set of scheduled coflows
S=[];

% Link capacities
tmp = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
B = [tmp.linkCapacity];

% Initializing array of completion times in isolation
gammas = zeros(1,n_coflows);

% Computing coflows completion times in isolation with full bandwidth
for c = coflows
    gammas(c.id) = utils.computeGamma(c,c.getFlowsVolume,B);
end

% Initializing the order of coflows
Order = zeros(1,n_coflows);

% Initialising the final cct of each coflow to zero
final_ccts = zeros(1,n_coflows);

% Initializing as structure to store rates of all flows at each step:
All_rates_by_step = zeros(sum([coflows.numFlows]),n_coflows);

% Store the number of flows by coflows:
n_flows_by_coflows = [coflows.numFlows];

% Array that stores the offset of flows according to their coflows
index_bases = [0 cumsum(n_flows_by_coflows(1:n_coflows-1))];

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
    avg_ccts = Inf(1,n_coflows);
    
    % Multi dimensional structure that stores data to avoid unnecessary
    % computings
    the_memory = cell(n_coflows,1);
    
    % Shadow Scheduling each coflow that is not in S
    for c = coflows(setdiff([coflows.id],S))
        
        % Store c id:
        the_memory{c.id}.c_id = c.id;
        
        % Initialize the array of ccts
        ccts = zeros(1,n_coflows);

        % Fill the array of ccts with already scheduled coflows if step > 1
        if step > 1
            all_scheduled_indexes = find(final_ccts);
            ccts(all_scheduled_indexes) = final_ccts(all_scheduled_indexes);
            % Find CCT of coflow c in last scheduled data
            ccts(c.id) = last_scheduled_data{1}.all_ccts(c.id);           
        else
            ccts(c.id) = gammas(c.id);
        end
        
        % Array of ascendant non zero ccts:
        sorted_ccts = sort(ccts(ccts>0)); % sort non zero ccts
               
        % Store cct in memory:
        the_memory{c.id}.cct_c = ccts(c.id);
        
        %% Syncronized rates for c
        if step == 1
            % Compute synchronized rates as in Varys
            sync_f_rates = round(c.getFlowsVolume/gammas(c.id),6);
        else
            % Find synchronized rates of c in the last scheduled data:
            sync_f_rates = last_scheduled_data{1}.c1_data{c.id}.c1_sync_f_rates;
        end        
        
        %% Compute matrix of rates up to current step when c is shadow scheduled      
        % Now we need the available bandwidth for each timeslots: for that, we
        % can use the structure All_rates_by_step (which is set up to
        % step-1)
        % We are at step number 'step', thus there are 'step' timeslots, but we don't know yet the
        % bounds order between ccts of already scheduled coflows, and ccts(c.id).

        % Let's first initialize a matrix of tot_n_flows x number of steps:
        matrix_rates = zeros(sum([coflows.numFlows]),step);
        
        %% case of step > 1:
        if step > 1            
            % we know the rates for allready scheduled coflows in previous 
            % timeslots (i.e: in step-1 timeslots):
            matrix_rates(:,1:step-1) = All_rates_by_step(:,1:step-1);
            
            % Now we need to determine the place of the new timeslot (which depends on
            % ccts(c.id)). If several timeslots end at same cct as c, place
            % is the last of such timeslots (to keep priority order).
            place = find(sorted_ccts == ccts(c.id),1,'last');
            % For all timeslots < place, the rates of already scheduled coflows remain the same
            if(place == step) % if c is the last to finish, all the 
                              % scheduled coflows are already finished in 
                              % the current timeslot:
                matrix_rates(:,place) = 0;
            else % for j == place, column j is a duplicata of column j+1, 
                 %and for all timeslots j > place, the column j becomes column j+1
                % We need to push each column one step ahead from column corresponding to place:
                current_column = matrix_rates(:,place);
                for j = place:step-1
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
            for k=setdiff(find(ccts == ccts(c.id)),c.id)
                index_base = index_bases(k);
                range = index_base+1:index_base+n_flows_by_coflows(k);
                matrix_rates(range,place) = matrix_rates(range,place-1);
            end
        end

        %% Rates for coflow c in all timeslots are known (it's sync_f_rates)
        % We need to retrieve the correct range for flows of coflow c:
        index_base = index_bases(c.id);
        range = index_base+1:index_base+c.numFlows;
        % Thus the rows corresponding to coflow c becomes:
        matrix_rates(range,:) = sync_f_rates(:,:)';

        %% We are now able to compute the available bandwidth in each timeslots:
        Brem = repmat(B,step+1,1);
        % Note: one step ahead (i.e: at step+1), Brem is full again, thus equal to B
        Brem(1:step,:) = max(Brem(1:step,:) - ([coflows.indicator]*matrix_rates)',0);
        
        % Store data
        the_memory{c.id}.matrix_rates = matrix_rates;
        the_memory{c.id}.Brem = Brem;  

        %% From now, not usefull if in last step
        if step < n_coflows
            % We need an array to store deltas of ordered ccts:
            deltas_ccts = zeros(1,step);
            deltas_ccts(1) = sorted_ccts(1);
            if step > 1
                for j = 2:step
                    deltas_ccts(j) = sorted_ccts(j)-sorted_ccts(j-1);
                end
            end
            
            % Store data
            the_memory{c.id}.c_deltas = deltas_ccts;
            
            %% Coflow c is shadow scheduled
            % We need to compute the ccts of all unscheduled coflows c1 != c
            % according to the the available bandwidth in each timeslot (from 1 to current step + 1):
            
            % Initialize data structure that stores data for each c1 != c
            the_memory{c.id}.c1_data = cell(n_coflows,1);
            
            % -> all is ready to go one step ahead:  all c1 not in (S U {c.id})
            
            %% Compute rates and CCT of all unscheduled coflows according to allocation for coflow c
            for c1 = coflows(setdiff([coflows.id],union(S, c.id)))
                % Store volume of each flow of c1 at step 1 (initial step):
                c1_f_vol = c1.getFlowsVolume;
                c1_rem_f_vol = zeros(step+1,c1.numFlows);
                c1_rem_f_vol(1,:) = c1_f_vol;
                
                % Compute total vol of activable flows of c1 on each link at
                % initial step:
                %
                % - First compute or get links used by each flow, and compute
                %   activable flows of c1 in first timeslot
                %   Note: at step+1, all flows are activable (full bw
                %   available)
                activable_f = ones(step+1,c1.numFlows);
                if step == 1 % Initialize f_links or find it in stored data
                    if c.id == 1 || (c.id == 2 && c1.id == 1) % f_links had never been computed yet
                        f_links = cell(c1.numFlows,1);
                    else % f_links are stored in c1_data of the first 2 coflows in the_memory
                        if c1.id == 1
                            f_links = the_memory{2}.c1_data{c1.id}.c1_f_links;
                        else
                            f_links = the_memory{1}.c1_data{c1.id}.c1_f_links;
                        end
                    end
                else % f_links are already stored in last_scheduled_data
                    f_links = last_scheduled_data{1}.c1_data{c1.id}.c1_f_links;
                end
                % Compute f_links if necesssary, and set activable state
                % for each flow j for first timeslot:
                for j = 1:c1.numFlows
                    if step == 1 && (c.id == 1 || (c.id == 2 && c1.id == 1)) % f_links are not computed yet
                        f_links{j} = find(c1.indicator(:,j));
                    end
                    if sum(~Brem(1,f_links{j})) % no bw available in links us by flow j in first timeslot
                        activable_f(1,j) = 0;
                    end
                end
                
                % - Then compute total remaining volume of activable flows of c1 on each link
                c1_tot_act_r_vol = zeros(step+1,length(B));
                c1_tot_act_r_vol(1,:) = (c1.indicator*(c1_rem_f_vol(1,:).*activable_f(1,:))')';
                
                
                % Compute rate of each flow of coflow c1 on each timeslot
                % Also set a slot for the next step (usefull to compute
                % synchronized rates)
                c1_f_rates = zeros(step+1,c1.numFlows);
                % B_rem_c1 is the available bandwidth in each timeslot
                % considering the allocation to flows of c1
                Brem_c1 = Brem; % when the process starts, c1 uses no ressource yet
                % Flows completion time:
                fcts = zeros(1,c1.numFlows);
                for s = 1:step+1
                    % rates on step s:
                    
                    %% Rate allocation and backfilling
                    c1_f_rates = ResourceAllocationAlgos.OnePARIS_Allocation.backfilling_allocation(c1,s,activable_f,...
                        c1_rem_f_vol,c1_tot_act_r_vol,Brem,c1_f_rates);
                    
                    % flow completion times
                    for j = 1:c1.numFlows
                        fct_increment = 0;
                        if c1_rem_f_vol(s,j) && activable_f(s,j)  % case of active flow
                            % completion time increment for flow j
                            if s < step+1
                                if round(c1_f_rates(s,j)*deltas_ccts(s)-c1_rem_f_vol(s,j),6) >= 0
                                    fct_increment = round(c1_rem_f_vol(s,j)/c1_f_rates(s,j),6);
                                else
                                    fct_increment = deltas_ccts(s);
                                end
                            else
                                fct_increment = round(c1_rem_f_vol(s,j)/c1_f_rates(s,j),6);
                            end
                        else % case of inactive flow
                            c1_f_rates(s,j) = 0;
                            if c1_rem_f_vol(s,j)
                                fct_increment = deltas_ccts(s);
                            end
                        end
                        % Update flow completion time:
                        fcts(1,j) = fcts(1,j) + fct_increment;
                        
                        % Update the remaining bw in timeslot s after
                        % allocation
                        Brem_c1(s,:) = max(Brem(s,:)-(c1.indicator*(c1_f_rates(s,:))')',0);
                        
                        % Update activable state of flow j in next step
                        if s <= step
                            if sum(~Brem(s+1,f_links{j}))
                                activable_f(s+1,j) = 0;
                            end
                        end
                    end
                    % Compute remaining volume of each flow of coflow c1 for next
                    % timeslot:
                    if(s<=step)
                        c1_rem_f_vol(s+1,:) = max(0,round(c1_rem_f_vol(s,:)-c1_f_rates(s,:)*deltas_ccts(s),6));
                        %% TEST ROUNDING PB RESOLUTION
                        c1_rem_f_vol(s+1,:) = round(c1_rem_f_vol(s+1,:),5);
                        %  END TEST
                        %%
                        % Compute total remaining volume of activable flows of
                        % coflow c1 on each link for next timeslot:
                        c1_tot_act_r_vol(s+1,:) = (c1.indicator*(c1_rem_f_vol(s+1,:).*activable_f(s+1,:))')';
                    end
                end
                
                % Store data
                the_memory{c.id}.c1_data{c1.id}.c1_rem_f_vols = c1_rem_f_vol;
                the_memory{c.id}.c1_data{c1.id}.c1_total_rem_vol_by_link = c1_tot_act_r_vol;
                the_memory{c.id}.c1_data{c1.id}.c1_f_rates = c1_f_rates;
                the_memory{c.id}.c1_data{c1.id}.c1_f_links = f_links;
                
                % Store CCT of coflow c1
                ccts(c1.id) = round(max(fcts),5);
                
                %% Synchronizing flows of c1:
                % c1 is to be shadow scheduled one step ahead, thus nb of steps
                % is step+1
                c1_sync_f_rates = zeros(step+1,c1.numFlows);
                
                % Need to sort ccts of c, c1, and already scheduled coflows:
                shadow_ccts = final_ccts;
                shadow_ccts(c.id) = ccts(c.id);
                shadow_ccts(c1.id) = ccts(c1.id);
                % sort the shadow vector of positive ccts:
                shadow_ccts = sort(shadow_ccts(shadow_ccts>0));
                % Store the position of c1's cct in sorted shadow_ccts:
                % it's the last position of all ccts equal to ccts(c1.id)
                pos_c1_cct = find(shadow_ccts == ccts(c1.id),1,'last');
                
                % Store the timeslots in which each flow of c1 ends:
                c1_f_last_ts = zeros(1,c1.numFlows);
                for j = 1:c1.numFlows
                    c1_f_last_ts(j) = find(c1_f_rates(:,j),1,'last');
                end
                % Remind the timeslot in which c1 ends
                p_max_c1 = max(c1_f_last_ts);
                
                % Synchronization of flows: strategy is uniform among all steps
                % Idea: for each flow j, the upddated rate of rate r_s in each
                %       timeslot s is alpha_j*r_s such that the flow j ends
                %       at time cct(c1)
                for j = 1:c1.numFlows
                    
                    % store the timeslot p_j where the flow j ends
                    p_j = c1_f_last_ts(j);
                    
                    % compute the cumulative sum of volume of flow j processed
                    % in each timeslot until p_max_c1
                    sum_vol = 0;
                    for s = 1:p_max_c1
                        delta = shadow_ccts(s);
                        if s == p_max_c1
                            delta = ccts(c1.id);
                        end
                        if s > 1
                            delta = delta-shadow_ccts(s-1);
                        end
                        if s > p_j
                            c1_f_rates(s,j) = min(Brem_c1(s,f_links{j}));
                            % update Brem_c1 for this timeslot
                            Brem_c1(s,f_links{j}) = max(Brem_c1(s,f_links{j})-c1_f_rates(s,j),0);                 
                        end
                        sum_vol = sum_vol + c1_f_rates(s,j)*delta;
                    end
                    
                    % compute alpha_j
                    alpha_j = round(c1_f_vol(j)/sum_vol,6);
                    
                    % update rates in timeslots 1 -> p_max_c1
                    c1_sync_f_rates(1:p_max_c1,j) = alpha_j*c1_f_rates(1:p_max_c1,j);
                    
                    % update Brem_c1 with new rates:
                    Brem_c1(:,f_links{j}) = min(Brem_c1(:,f_links{j}) + ...
                        repmat(c1_f_rates(:,j)-c1_sync_f_rates(:,j),1,2),1);
                end
                
                % Special case where several coflows end at same time as c1
                if p_max_c1 < pos_c1_cct
                    for tt = p_max_c1+1:pos_c1_cct
                        c1_sync_f_rates(tt,:) = c1_sync_f_rates(p_max_c1,:);
                    end
                end
                
                % Store the rates of synchronized flows of c1
                the_memory{c.id}.c1_data{c1.id}.c1_sync_f_rates = c1_sync_f_rates;
                
                % End of synchronization
                
                % Update to compute the metric:
                ccts(c1.id) = ccts(c1.id)+ccts(c.id);
            end
        end
        % all ccts are computed
        
        % Store the avg_cct when c is scheduled
        avg_ccts(c.id) = sum(ccts);
        
        if (sum(ccts>0)>1)
            avg_ccts(c.id) = avg_ccts(c.id) - ccts(c.id);
        end
        
        % Store the ccts of all coflows if c is scheduled in current step
        cct_c = ccts(c.id);
        the_memory{c.id}.all_ccts = ccts-cct_c;
        the_memory{c.id}.all_ccts(c.id) = cct_c;
          
    end
    % All unshceduled coflows are tested, and corresponding data are stored
    
    %% Randomly select one of the best coflows to schedule in current step
    min_indexes = find(avg_ccts == min(avg_ccts));
    r_ind = randi(length(min_indexes));
    c_ind = min_indexes(r_ind);
    
    % Update the order of scheduled coflows:
    Order(step) = c_ind;
    
    % Update the set of scheduled coflows
    S = union(S,c_ind);
        
    % Store the cct of the last scheduled coflow:
    final_ccts(c_ind) = the_memory{c_ind}.cct_c;
    
    % Update the structure that stores the rates of flows by step:
    All_rates_by_step(:,1:step) = the_memory{c_ind}.matrix_rates;
    
    % Keep traces of last scheduled coflow
    last_scheduled_data{1} = the_memory{c_ind};

end
% end of general step

 %% Formating and display outputs:
 
 % Display order:
 %Order
 output.op_order = Order;
 
 % Final ccts:
 output.final_ccts = final_ccts;
  
 % Compute average cct:
 final_avg_cct = sum(final_ccts)/length(coflows)
 output.final_avg_cct = final_avg_cct;
 
 % Sorted ccts
 final_sorted_ccts = sort(final_ccts);
 output.final_sorted_ccts = final_sorted_ccts;
 
 % Sorted unique ccts:
 final_unique_ccts = unique(final_ccts);
 output.final_unique_ccts = final_unique_ccts;
 
 % Remove useless timeslots (reduction to unique ccts)
 R = ResourceAllocationAlgos.OnePARIS_Allocation.get_ts_to_remove(final_ccts);
 final_rates = All_rates_by_step;
 final_rates(:,R) = [];
 output.final_rates = final_rates;
 
 % Compute the coflow volumes:
 coflow_volumes = zeros(1,n_coflows);
 for c = coflows
     coflow_volumes(c.id) = sum([c.flows.volume])*1e-6;
 end
 
end