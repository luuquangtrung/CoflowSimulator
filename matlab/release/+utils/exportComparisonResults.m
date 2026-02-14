

function exportComparisonResults(iter, result_struct, instance_name, file_name)

mm_out = result_struct.out{iter};

if iter == 1
    fid = fopen(file_name, 'w'); 
else
    fid = fopen(file_name, 'a+'); 
end

% Printing for dcoflow
fprintf(fid, strcat('Processing file TEST/', instance_name, '.txt\n'));
fprintf(fid, 'Nombre de coflows acceptes: %d\n', result_struct.nac(iter));
fprintf(fid, strcat('sigma=[',  strjoin(string(mm_out.order), ', '), ']\n'));
fprintf(fid, 'Weighted CAR: %.3f\n', result_struct.wrac(iter));

% fprintf(fid, strcat('sigma*=[', strjoin(string(tmp.ini_order_star), ', '), ']\n'));
% fprintf(fid, strcat('sigma=[',  strjoin(string(tmp.order), ', '), ']\n'));
% 
% tmp2 = {};
% for iii = 1:length(tmp.ccts_after_greedy) % ccts of all coflows in order (also rejected ones after greedy)
%     tmp2{iii} = num2str(round(tmp.ccts_after_greedy(iii), 2), '%.2f'); 
% end
% fprintf(fid, strcat('ccts=[', strjoin(tmp2, ', '), ']\n'));


%% Printing for {'sincronia', 'cs_mha'}
% fprintf(fid, strcat('sigma=[',  strjoin(string(mm_out.order), ', '), ']\n'));
% tmp2 = {};
% for iii = 1:length(mm_out.ccts_after_greedy) % ccts of all coflows in order (also rejected ones after greedy)
%     tmp2{iii} = num2str(round(mm_out.ccts_after_greedy(iii), 2), '%.2f'); 
% end
% fprintf(fid, strcat('ccts=[', strjoin(tmp2, ', '), ']\n'));
 

%% Printing for {'varys','CdsOptim','CdsRelax','w_CdsOptim','w_CdsRelax'}
% fprintf(fid, strcat('accepts=[',  strjoin(string(sort(mm_out.accepts)), ', '), ']\n'));
% fprintf(fid, '%d\n', mm_out.nac);
        
        

fclose(fid);



end











