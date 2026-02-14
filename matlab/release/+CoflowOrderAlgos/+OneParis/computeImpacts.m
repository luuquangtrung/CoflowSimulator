function imp_by_coflows = computeImpacts(fabric,coflows)
% Computes the number of impacts of coflows on each others
% NOTE: one impact is counted each time a coflow shares a link with another
% one
%
% Cedric Richier, LIA
% (c) LIA, 2020

n_links = fabric.numFabricPorts;

n_coflows = length(coflows);

coflows_indicator = zeros(n_links,n_coflows);

k = 0;

for c = coflows
    k = k+1;
    coflows_indicator(:,k) = max(c.indicator,[],2);
end

imp_by_coflows = sum(max(repmat(sum(coflows_indicator,2),1,n_coflows).*coflows_indicator-1,0),1);

end