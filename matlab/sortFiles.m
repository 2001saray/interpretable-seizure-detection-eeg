%% ----------------------------- sortFiles Function ----------------------------- %%
% Function %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%                                                                                  %								      
%   sortFiles( filesFolder, identifier, character )                               %				
%                                                                                  %
%   Retorna: filesFolder                                                           %
%                                                                                  %
%   Propósito: Ésta función permite organizar los archivos edf y tsv de            %
%              tal manera que los nombres se ecuentre organizados de manera        %
%              ascendente                                                          %
%                                                                                  %
%   Registro de Revisiones (Proceso de Depuración):                                %
%                                                                                  %
%   FECHA           RESPONSABLE                         COMENTARIOS                %
% -------------------------------------------------------------------------------- %
%   Aug 05/2023     Saray Andrea Isaza Vides            Implementación final       %        
%   Aug 05/2023     Diego Alejandro López Rodríguez     Implementación final       %
%                                                                                  %
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

function filesFolder = sortFiles(filesFolder, identifier, character)
n = 0;
    for d = 1:size(filesFolder,1)
        if filesFolder(d-n,identifier) ~= character
            filesFolder(size(filesFolder,1)+1,:) = filesFolder(d-n,:);
            filesFolder(d-n,:) = [];
            n = n + 1;
        end
    end
end
% -------------------------------------------------------------------------------- %