function matrix_flows = transformRatesArray(rates,ccts)
% Transforms the rates array to a temporal matrix M with one-second timeslots
% where M(i,t) is the volume of flow i transfered in timeslot [t-1 ; t]
% Parameters:
% - rates: the original array of rates given by the ordering algorithm
% - ccts: the ordered unique ccts of coflows
% Cedric Richier, LIA
% (c) LIA, 2020

% Compute max integer T such that max(ccts) <= T
floor_ccts = floor(ccts);

ceil_ccts = ceil(ccts);
T = ceil_ccts(end);
T = T + 5;

matrix_flows = zeros(size(rates,1),T);

deltas = zeros(1,length(ccts));
deltas(1) = ccts(1);
if length(ccts) > 1
    for k = 2:length(ccts)
        deltas(k) = ccts(k)-ccts(k-1);
    end
end

t_current = 1;
k = 1;

while k <= length(ccts) 
    for i = t_current:floor_ccts(k)
        matrix_flows(:,i) = rates(:,k);
    end
    t_current = floor_ccts(k);
    t_next = ceil_ccts(k);
    k_next = k+1;
    if t_next-t_current > 0
        max_k = find(ceil_ccts == ceil_ccts(k),1,'last');
        sum_vol = rates(:,k)*(ccts(k)-t_current);
        for kk = k_next:max_k
            sum_vol = sum_vol + rates(:,kk)*deltas(kk);
        end
        k_next = max(k_next, max_k);
        if k_next <= length(ccts) && ccts(k_next) ~= t_next
            matrix_flows(:,t_next) = sum_vol + rates(:,k_next)*(t_next - ccts(k_next -1));
        else
            matrix_flows(:,t_next) = sum_vol;
        end
    end
    k = k_next;
    t_current = t_next+1;
end

% Idea: for a given flow, compute the vol processed in each timeslot from 0
% to T


end