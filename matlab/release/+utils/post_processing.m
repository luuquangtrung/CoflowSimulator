% (c) 2022 Quang-Trung Luu (LAAS-CNRS)
% Post-processing
% Calculate:
% - Average nb of accepted coflows (nac)
% - Coflow acceptance rate (rac)
% - Weighted coflow acceptance rate (wrac)
% - Coflow completion time (cct)
% - Normalized coflow completion time (cct_norm)
% - Comparison of rac/cct against the reference method
% - Percentiles of rac/cct and rac/cct comparison against the reference method
% - Prediction error of DCoflow (predicted rac wrt actual rac)
% - Computing time: scheduling time (avg_t_sch) and total time (avg_time)


function Final = post_processing(inputs, mod_names, n_iters, Final)


n_methods = length(mod_names);


% Mean and std_dev of nac, rac, cct, and time
Final.avg_nac = zeros(n_methods, 2); % n_accept
Final.avg_rac = zeros(n_methods, 2); % r_accept
Final.avg_wrac = zeros(n_methods, 2); % weighted r_accept

Final.avg_cct = zeros(n_methods, 2); % cct
Final.avg_cct_norm = zeros(n_methods, 2); % cct
Final.avg_t_sch = zeros(n_methods, 2); % scheduling time
Final.avg_time = zeros(n_methods, 2); % time
   
% Comparison of rac and cct vs reference
Final.comp_rac = zeros(n_methods, n_iters);
Final.comp_cct = zeros(n_methods, n_iters);
Final.avg_comp_rac = zeros(n_methods, 1);
Final.avg_comp_cct = zeros(n_methods, 1);

% Percentile
Final.Pr_rac      = zeros(n_methods, 5); 
Final.Pr_cct      = zeros(n_methods, 5); 
Final.Pr_comp_rac = zeros(n_methods, 5); 
Final.Pr_comp_cct = zeros(n_methods, 5); 

% Prediction error of other methods than sincronia/maxCdsOptim/maxCdsRelax
Final.pred_err = zeros(n_methods, 1);

% Reference method
if ismember('maxCdsOptim', inputs.mod_names)
	reference = 'maxCdsOptim'; 
else
    reference = mod_names{end};
end

for mm = 1:n_methods
    mod_name = mod_names{mm};
    
    %%% Average n_accept, r_accept, cct
    Final.avg_nac(mm,:)  = [mean(Final.variant.(mod_name).nac), std(Final.variant.(mod_name).nac)];
    Final.avg_rac(mm,:)  = [mean(Final.variant.(mod_name).rac), std(Final.variant.(mod_name).rac)]; 
    Final.avg_wrac(mm,:) = [mean(Final.variant.(mod_name).wrac), std(Final.variant.(mod_name).wrac)]; 
    
    tmp = Final.variant.(mod_name).cct;
    tmp(isnan(tmp)) = mean(tmp(~isnan(tmp)));
    
    Final.variant.(mod_name).cct = tmp; % replace NaN by average values
    Final.avg_cct(mm,:) 	 = [mean(Final.variant.(mod_name).cct), std(Final.variant.(mod_name).cct)];
    Final.avg_cct_norm(mm,:) = [mean(Final.variant.(mod_name).cct_norm), std(Final.variant.(mod_name).cct_norm)]; 

    %---------------------------------------------------------------------------------------
    %%% Compare with reference method
    Final.comp_rac(mm,:) = (Final.variant.(mod_name).rac - Final.variant.(reference).rac) ...
                          ./Final.variant.(reference).rac;
    
    Final.comp_cct(mm,:) = (Final.variant.(mod_name).cct - Final.variant.(reference).cct) ...
                          ./Final.variant.(reference).cct;
						  
	Final.comp_cct_norm(mm,:) = (Final.variant.(reference).cct_norm - Final.variant.(mod_name).cct_norm) ...
								./Final.variant.(reference).cct_norm;
    %---------------------------------------------------------------------------------------
    
    %%% Average rapport of rac and cct
    % Final.avg_comp_rac(mm,:) = [mean(Final.comp_rac(mm,:)), std(Final.comp_rac(mm,:))];
    % Final.avg_comp_cct(mm,:) = [mean(Final.comp_cct(mm,:)), std(Final.comp_cct(mm,:))];
    Final.avg_comp_rac(mm) = sum(Final.comp_rac(mm,:))/n_iters;
    Final.avg_comp_cct(mm) = sum(Final.comp_cct(mm,:))/n_iters;
    
    %%% Percentiles
    Final.Pr_rac(mm, :) = [ prctile(Final.variant.(mod_name).rac, 01), ...
                            prctile(Final.variant.(mod_name).rac, 10), ...
                            prctile(Final.variant.(mod_name).rac, 50), ...
                            prctile(Final.variant.(mod_name).rac, 90), ...
                            prctile(Final.variant.(mod_name).rac, 99) ];
                                
    Final.Pr_cct(mm, :) = [ prctile(Final.variant.(mod_name).cct, 01), ...
                            prctile(Final.variant.(mod_name).cct, 10), ...
                            prctile(Final.variant.(mod_name).cct, 50), ...
                            prctile(Final.variant.(mod_name).cct, 90), ...
                            prctile(Final.variant.(mod_name).cct, 99) ];
							
	Final.Pr_cct_norm(mm, :) = [prctile(Final.variant.(mod_name).cct_norm, 01), ...
								prctile(Final.variant.(mod_name).cct_norm, 10), ...
								prctile(Final.variant.(mod_name).cct_norm, 50), ...
								prctile(Final.variant.(mod_name).cct_norm, 90), ...
								prctile(Final.variant.(mod_name).cct_norm, 99) ];

    Final.Pr_comp_rac(mm, :) = [prctile(Final.comp_rac(mm,:), 01), ...
                                prctile(Final.comp_rac(mm,:), 10), ...
                                prctile(Final.comp_rac(mm,:), 50), ...
                                prctile(Final.comp_rac(mm,:), 90), ...
                                prctile(Final.comp_rac(mm,:), 99) ];
                                              
    Final.Pr_comp_cct(mm, :) = [prctile(Final.comp_cct(mm,:), 01), ...
                                prctile(Final.comp_cct(mm,:), 10), ...
                                prctile(Final.comp_cct(mm,:), 50), ...
                                prctile(Final.comp_cct(mm,:), 90), ...
                                prctile(Final.comp_cct(mm,:), 99) ];   

	Final.Pr_comp_cct_norm(mm, :) = [prctile(Final.comp_cct_norm(mm,:), 01), ...
									prctile(Final.comp_cct_norm(mm,:), 10), ...
									prctile(Final.comp_cct_norm(mm,:), 50), ...
									prctile(Final.comp_cct_norm(mm,:), 90), ...
									prctile(Final.comp_cct_norm(mm,:), 99) ];							
                            
   %%% Prediction error of other methods than sincronia/maxCdsOptim/maxCdsRelax
    if inputs.mod_option.(mod_name).runPredictCct
        Final.pred_err(mm) = mean(Final.variant.(mod_name).pred_err);
    end
        
   %%% Computing time
   Final.avg_t_sch(mm,:) = [mean(Final.variant.(mod_name).t_sch), std(Final.variant.(mod_name).t_sch)];
   Final.avg_time(mm,:) = [mean(Final.variant.(mod_name).time), std(Final.variant.(mod_name).time)];
   
end