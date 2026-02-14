% (c) 2022 Quang-Trung Luu (LAAS-CNRS)
% Export network instance to text file
% Inputs:
% - trace_type: type of network traces, either 'random' or 'facebook'
% - fabric, coflows: objects representing the fabric and set of coflows
% Outputs:
% - exported file in the predefined path ('instance_path/instance_file.txt')

function fromTracesToText(trace_type, fabric, coflows, fname)

global params;

n_links    = fabric.numFabricPorts;     % nb of fabric ports (ingress+egress)  
n_machines = n_links/2;                 % nb of machines
n_coflows  = length(coflows);           % nb of coflows


% Writing to text file
fid = fopen(fname,'w');

trace_ids = struct('synthetic', 0, 'facebook', 1); % 0 if synthetic and 1 if facebook trace
fprintf(fid, '%d\n', trace_ids.(trace_type));
fprintf(fid, '%d\n\n', n_coflows);

for c = coflows
    fprintf(fid, '%d %d %.3f %.5f %d\n', c.id, c.weight, c.arrival, c.deadline, c.numFlows);
    for f = c.flows
       fprintf(fid, '%d%d %.5f 2 %d %d\n', c.id, f.id, f.volume, f.links(1), f.links(2)); 
    end
    fprintf(fid, '\n');
end

portCapacity = [[fabric.machinesPorts.ingress] [fabric.machinesPorts.egress]];
portCapacity = [portCapacity.linkCapacity];

fprintf(fid, '%d\n', n_links);
for i = 1:n_links
   fprintf(fid, '%d %d\n', i, portCapacity(i)); 
end

fclose(fid);

end