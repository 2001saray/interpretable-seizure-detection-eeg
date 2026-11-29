%% ---------------------------- getSeizureInterval ------------------------------ %%
% Function %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%                                                                                  %
%   getSeizureIntervals(Folder_list, tsv_files, path)                              %
%                                                                                  %
%   Retorna: matrix_intervals                                                      %
%                                                                                  %
%   Propósito: Ésta función genera la matriz de intervalos de crisis, la           %
%              cual es una matriz de dimensiones 22 x 42 reducido en forma de      %
%              celda, porque un solo archivo podía tener más de un intervalo de    %
%              crisis. Lo que hace la función, es extraer información específica   %
%              de los archivos de texto tsv, que es donde se encuentran las        %
%              anotaciones, y los intervalos de crisis hacen parte de esas         %
%              anotaciones, por lo cual se ignora lo que empieza con un caracter   %
%              en específico, y se tiene en cuenta lo que es numérico. Algo a      %
%              tener en cuenta es que todos los pacientes tienen una cantidad      %
%              diferente de grabaciones, por esa razón, se obtiene el máximo       %
%              número de grabaciones entre los 42 pacientes, y se establece este   %
%              valor como el número de filas (grabaciones), y se rellena con ceros %
%              los intervalos, si un paciente no cuenta con esa cantidad de        %
%              grabaciones, todo para poder implementar una matriz dimensional     %
%              correcta.                                                           %
%                                                                                  %
%   Registro de Revisiones (Proceso de Depuración):                                %
%                                                                                  %
%   FECHA           RESPONSABLE                         COMENTARIOS                %
% -------------------------------------------------------------------------------- %
%   Sep 20/2023     Saray Andrea Isaza Vides            Implementación final       %
%   Sep 20/2023     Diego Alejandro López Rodríguez     Implementación final       %
%                                                                                  %
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

function matrix_intervals = getSeizureIntervals(Folder_list, tsv_files, path);
    % Numero máximo de filas de archivos tsv de todos los pacientes
    for l = 1:size(Folder_list,1)
        matrix_tsv_rows(l) = size(tsv_files.('Subject' + string(l)),1);
    end
    Max_number_tsvrows = max(matrix_tsv_rows);
    % Lectura archivo tsv y almacenamiento intervalo de crisis
    for j = 1:size(Folder_list,1) 
        for n = 1:size(tsv_files.('Subject' + string(j)),1)
            tsv_data = string(table2cell(readtable((fullfile(path,Folder_list(j),tsv_files.('Subject' + string(j))(n,1))),"FileType","text")));
            clc
            index_interval = 1;
            for a = 1:size(tsv_data, 1)
                if tsv_data(a,1) ~= '#'
                    data_interval(index_interval,:) = str2double(tsv_data(a,1:2));
                    index_interval = index_interval + 1;
                end
            end
            if (exist('data_interval','var')) == 1
                matrix_intervals(n,j) = {data_interval};
                m_gato(n,j) = 1;
            else
                matrix_intervals(n,j) = {[0, 0]};
                m_gato(n,j) = 0;
            end
            clear data_interval tsv_data
        end
        matrix_intervals(n+1:Max_number_tsvrows,j) = {[0, 0]};
    end
    for z = 1:size(matrix_intervals,2)
        for b = 1:size(matrix_intervals,1)
            interval_sz = cell2mat(matrix_intervals(b,z));
            for r = 1:size(interval_sz,1)
                for m = 1:size(interval_sz,2)
                    if(isnan(interval_sz(r,m)))
                        interval_sz(r,m) = interval_sz(r,m-1);
                        matrix_intervals(b,z) = {interval_sz};
                    end
                end
            end

        end
    end
end
% -------------------------------------------------------------------------------- %