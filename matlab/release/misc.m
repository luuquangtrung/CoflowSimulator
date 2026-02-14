% Get all PDF files in the current folder
files = dir('*.txt');


% Loop through each
for id = 1:length(files)
    % Get the file name (minus the extension)
    [~, f] = fileparts(files(id).name);
    movefile(files(id).name, strcat('on_synthetic_nobatch_', f, '.txt'));
    %movefile(files(id).name, strcat('on_synthetic_batch_', f(1:9), '_lam1p0_', f(14:18), '.txt'));
end