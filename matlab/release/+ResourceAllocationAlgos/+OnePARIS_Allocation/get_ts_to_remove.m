function R = get_ts_to_remove(ccts)
% Computes the ranges that correspond to non unique Coflow Completion
% Times(CCTs)
% Returns a structure R that stores the first and last index of each
% duplicated CCT sorted in the ascendant order
% Parameters:
% - ccts: an array filled with coflow completion times
% Cedric Richier, LIA
% (c) LIA, 2020

% ccts = [ 1 3 5 5 5 2 6 6 3 4];

sorted_ccts = sort(ccts);
unique_ccts = unique(sorted_ccts);

%C = sum(sorted_ccts(:) == unique_ccts);
C = zeros(1,length(unique_ccts));
for i = 1:length(unique_ccts)
    C(i) = sum(sorted_ccts == unique_ccts(i));
end

len = sum(C>1);
ranges = struct();
if len
    it = 0;
    ii = 1;
    for i = 1:length(C)
        if C(i) > 1
            it = it+1;
            if ii == 1
                ii = i;
            end
            ranges(it).first = ii;
            ranges(it).last = ii+C(i)-1;
        end
        ii = ii + C(i);
    end
end

R = [];
if isfield(ranges,'first')
    for r = 1:length(ranges)
        if r == 1
            R = ranges(r).first+1:ranges(r).last;
        else
            R = union(R,ranges(r).first+1:ranges(r).last);
        end
    end
end

end
