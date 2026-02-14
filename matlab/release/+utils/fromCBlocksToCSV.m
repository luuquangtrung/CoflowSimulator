function [T, c_arrivals, c_deadlines] = fromCBlocksToCSV(file_name,c_blocks)

%file_name = 'test_from_txt.csv';

% time_unit expressed in number of seconds
time_unit = 1e-3;

c_data = cell2mat(c_blocks.c_data);

n_coflows = size(c_data,1);
tot_n_flows = sum(c_data(:,end));

flowID    = zeros(tot_n_flows,1);
coflowID  = zeros(tot_n_flows,1);
src       = zeros(tot_n_flows,1);
dst       = zeros(tot_n_flows,1);
bandwidth = zeros(tot_n_flows,1);
weight    = zeros(tot_n_flows,1);

T = table(flowID,coflowID,src,dst,bandwidth,weight);

c_arrivals = zeros(n_coflows,1);
c_deadlines = -ones(n_coflows,1);

f_id_base = 0;

for k = 1:n_coflows
    
    % coflow data
    c_data = c_blocks.c_data{k};
    c_id = cast(c_data(1),'int32');
    c_w  = 1;
    % arrival and deadline are expressed in number of time_units
    c_arrivals(k) = ceil(c_data(3)/time_unit);
    c_deadlines(k) = ceil(c_data(4)/time_unit);
    
    % flows block
    flows = c_blocks.flows_block{k};
    n_flows = cast(c_data(5),'int32');
    for j = 1:n_flows
        f_id              = f_id_base + j;
        T.flowID(f_id)    = f_id;
        T.coflowID(f_id)  = c_id;  
        T.src(f_id)       = cast(flows(j,4),'int32');          
        T.dst(f_id)       = cast(flows(j,5),'int32');

        T.bandwidth(f_id) = flows(j,2);
        T.weight(f_id)    = c_w;
    end
    f_id_base = f_id_base + n_flows;
end

writetable(T,file_name);

end