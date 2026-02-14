function [fabric,coflows] = txt2Coflows(input_file,output_file)

% Build cblock from formatted text
c_blocks = utils.build_cblocks_from_txt(input_file);

csv_tmp_file = 'csv_tmp.csv';

% From cblock build csv file
[~,c_arrivals,c_deadlines] = utils.fromCBlocksToCSV(csv_tmp_file,c_blocks);

% From csv file build fabric and coflows 
n_machines = c_blocks.n_machines;
utils.fromCSVToCoflows(csv_tmp_file,n_machines,0,output_file);

load(output_file,'fabric','coflows');

% Additional parameters of coflows
k = 0;
for c = coflows
    k = k+1;
    c.arrival = c_arrivals(k);
    c.deadline = c_deadlines(k);
end

% Modify link capacities
portCapacity = c_blocks.portCapacity;
for k = 1:n_machines
   fabric.machinesPorts(k).ingress.linkCapacity = portCapacity(k);
   fabric.machinesPorts(k).egress.linkCapacity = portCapacity(n_machines+k);
end


save(output_file, 'fabric', 'coflows');

delete(csv_tmp_file);

end