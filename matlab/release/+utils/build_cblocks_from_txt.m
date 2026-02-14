function c_blocks = build_cblocks_from_txt(file_name)
% Build a matlab structure representing an online instance from a txt file

% Returns c_blocks, a structure containing two fields:
% - c_blocks.c_data: a nb_coflows x 1 cell array gathering information
%   about each coflow
% - c_blocks.flows_block: a nb_coflows * 1 cell array wher a cell contains
%   information about each flow of a coflow

% Parameters:
% - file_name: the name of the input txt file

% Cedric Richier, LIA
% (c) LIA, 2022

%% Open file
f_ID = fopen(file_name,'r');

%% Process file
header = fscanf(f_ID,'%d',[1,2]);

n_coflows = header(2);
c_blocks.c_data = cell(n_coflows,1);
c_blocks.flows_block = cell(n_coflows,1);

for k = 1:n_coflows
    c_data = fscanf(f_ID,'%d %d %f %f %d',[5,1])';
    n_flows = c_data(end);
    c_blocks.c_data{k} = c_data;
    c_blocks.flows_block{k} = fscanf(f_ID,'%d %f %d %d %d',[5,n_flows])';
end

n_links = fscanf(f_ID,'%d',[1,1])';
n_machines = n_links/2;
portCapacity = zeros(1, n_links);
for k = 1:n_links
    fabric_data{k} = fscanf(f_ID,'%d %d',[2,1])';
    portCapacity(k) = fabric_data{k}(2);
end
c_blocks.n_machines = n_machines;
c_blocks.portCapacity = portCapacity;

        

%% Close file
fclose(f_ID);

end