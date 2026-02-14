% LAST MODIFIED: 04/12/2020

path = '/home/aarfaoui/Documents/MATLAB/coflows/Pricing_v6/Instances_test_2020.10.20/mat_files/*.mat'; % path to instances

d = dir(path);             % only looking for .mat-Files           
Number_mat = length(d);    % number of .mat-Files


for i=1:Number_mat
    
    if (i ~= 10)
        continue;
    else
        
        w_size = 10; % window that allows to say that price is stable or not
        epsi = 1e-4; % max price on links (for a given coflow) should not exceed epsi
        
        minRate = 1e-2;  % rate threshold
        % if f.rate <= minRate ==> f.rate = 0
        % else  f.rate remains the same
        maxPrice = 100;  % price limit (prices of coflows on each link should not exceed maxPrice)
        beta = 1;      % parameter for price updating
        
        updateVolStep = 1500;
        
        fileName = ['coflows_' num2str(i) '.mat']; % mat-File of the instance to be used
        load(fileName) % Load the instance
        f_vol = [coflowStruct.f_vol]; % volumes of all the flows
%         div = mean(f_vol);
        div= 1;
        
%         [coflows, av_CCT_noUp, CCTs_noUp, nb_iter_noUp, plotStruct_noUp, f_indicator_noUp] = offlinePricing(fileName,minRate,maxPrice,beta,div);
%         save(fileName, 'CCTs_noUp', 'av_CCT_noUp', 'nb_iter_noUp', 'plotStruct_noUp', 'f_indicator_noUp','coflows','-append')
%         clear;
        
        [coflows, av_CCT_periodic, CCTs_periodic, nb_iter_periodic, plotStruct_periodic, f_indicator_periodic] = offlinePricingVolumeUpdate(fileName,updateVolStep,minRate,maxPrice,beta,div,w_size,epsi);
        save(fileName, 'CCTs_periodic', 'av_CCT_periodic', 'nb_iter_periodic', 'plotStruct_periodic', 'f_indicator_periodic','coflows','-append')
        clear;
    end
    
    
        % [coflows, av_CCT, CCTs, nb_iter, plotStruct, f_indicator] = offlinePricing(fileName,minRate,maxPrice,beta,div);
        % save resultsPrincingOffline2 coflows av_CCT CCTs nb_iter plotStruct inputs    
    
    
%     [coflows, av_CCT_depart, nb_iter_depart, plotStruct_depart, f_indicator_depart] = offlinePricingVolumeUpdateDepartures(fileName,minRate,maxPrice,beta,div);
%     save resultsPrincingOffline_vud1 coflows_volUpdateDepart av_CCT_volUpdateDepart nb_iter_volUpdateDepart plotStruct_volUpdateDepart

%     save(fileName, 'av_CCT_depart', 'nb_iter_depart', 'plotStruct_depart', 'f_indicator_depart','coflows','-append')
end
