function c_f_rates = backfilling_allocation(c,s,activable_f,c_rem_f_vol,...
    c_tot_act_r_vol,Brem,c_f_rates)
% Process a backfilling rate allocation to flows of a given coflow c in a
% given timeslot s, based on the idea that all flows must have at least one
% of its used links fully utilized
%
% Returns the updated matrix c_f_rates of rates for flows of coflow c
%
% Parameters:
% - c: the coflow object to consider
% - s: a given timeslot index
% - activable_f: the matrix of activable state of flows of c
% - c_rem_f_vol: the matrix of remaining volume of flows of c in each
%   timeslots
% - c_tot_act_r_vol: the matrix of total volume sent by coflow c in each
%   link for each timeslot
% - Brem: the matrix of remaining bandwitdth in each link for each timeslot
% - c_f_rates: the matrix of rates for flows of coflow c in each timeslot
%
% Cedric Richier, LIA
% (c) LIA, 2020

active_f = zeros(1,c.numFlows);
for j = 1:c.numFlows
    active_f(j) = activable_f(s,j) && c_rem_f_vol(s,j);
end
%backfill = sum(find(active_f)) && sum(c1_rem_f_vol(s,:));
% if(sum(find(active_f)))
%     backfill = true;
% end
tot_s_rem_vol = c_tot_act_r_vol(s,:);
indicator_s = c.indicator;
Brem_s = Brem(s,:);
%c1_f_rates(s,:) = 0;

% first fill:
for j = find(active_f)
    c_f_rates(s,j) = min(Brem_s(c.flows(j).links').*...
        round((c_rem_f_vol(s,j)./tot_s_rem_vol(c.flows(j).links')),6));
end
% update Brem_s:
Brem_s(:) = max(Brem_s(:)- indicator_s*c_f_rates(s,:)',0);
Brem_s(Brem_s <= 1e-5) = 0;
% update active states ,total in links and indicator
for j = 1:c.numFlows
    if active_f(j)
        if(sum(~Brem_s(c.flows(j).links')))
            tot_s_rem_vol(c.flows(j).links') = max(tot_s_rem_vol(c.flows(j).links')-c_rem_f_vol(s,j),0);
            active_f(j) = 0;
            indicator_s(:,j) = 0;
        end
    end
end

% Backfilling:
backfill = sum(find(active_f));
while(backfill)
    additional_rates = zeros(1,c.numFlows);
    % filling
    for j = find(active_f)
        additional_rates(j) = min(Brem_s(c.flows(j).links').*...
            round((c_rem_f_vol(s,j)./tot_s_rem_vol(c.flows(j).links')),6));
        c_f_rates(s,j) = c_f_rates(s,j) + additional_rates(j);
    end
    % update Brem_s:
    Brem_s(:) = max(Brem_s(:)-indicator_s*additional_rates(1,:)',0);
    Brem_s(Brem_s <= 1e-5) = 0;
    % update active states, total in links and indicator
    for j = 1:c.numFlows
        if active_f(j)
            if(sum(~Brem_s(c.flows(j).links')))
                tot_s_rem_vol(c.flows(j).links') = max(tot_s_rem_vol(c.flows(j).links')-c_rem_f_vol(s,j),0);
                active_f(j) = 0;
                indicator_s(:,j) = 0;
            end
        end
    end
    % update backfill variable:
    backfill = sum(find(active_f));
end

end


