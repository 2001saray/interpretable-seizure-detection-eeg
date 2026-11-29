%% ==================================================================
%  01 - PREPROCESSING - SeizeIT1
%  ------------------------------------------------------------------
%  Reads the original EDF recordings (19 scalp EEG channels, 250 Hz),
%  applies a 0.5 Hz high-pass filter and a 49.8-50.2 Hz notch filter
%  (Butterworth, order 6, zero-phase with filtfilt; see
%  conditioningFilter.m), cuts each recording into 3-s windows without
%  overlap, removes the mean of each window and saves one file per
%  recording in Processed_Tensors (windows_tensor: windows x 750 x 19).
%
%  Note: the "labels" saved here are NOT used in the thesis. The final
%  labels (expert 1, with exclusions) are built in
%  notebooks/01_data_loading.ipynb.
%
%  The last section rebuilds metadata.mat from the processed files.
%  ==================================================================
%% clear all, clc
%% 0. LECTURA DISCO: asignación disco externo actual
tic % Medición tiempo ejecución (Inicio)
ascii_code_dec = 65; w = false;
while w ~= true
    external_drive = string(char(ascii_code_dec)) + ":\";
    w = isfolder(external_drive + "Datos_crisis\");
    ascii_code_dec = ascii_code_dec + 1;
    if ascii_code_dec > 90
        w = true;
    end
end
clear w ascii_code_dec
cd(external_drive + "Datos_crisis\Software_implementation\");
time_exec(1) = toc;

%% 1. BASE DE DATOS: Extracción señales EEG
tic
path = [external_drive + "Datos_crisis\SeizeIT1\"];
Folder_list = string(ls(fullfile(path,'*P_ID*')));

for i = 1:size(Folder_list,1)
    edf_files.('Subject' + string(i)) = strtrim(string(sortFiles(char(ls(fullfile(fullfile(path,Folder_list(i)),'*.edf*'))), 10, '.')));
    tsv_files.('Subject' + string(i)) = strtrim(string(sortFiles(char(ls(fullfile(fullfile(path,Folder_list(i)),'*a1.tsv*'))), 10, '_')));
end
clear i

%% 1.1. Obtención de la matriz de crisis
[matrix_intervals, m_gato] = getSeizureIntervals(Folder_list, tsv_files, path);
time_exec(2) = toc;

%% CREAR CARPETA PARA GUARDAR TENSORES
output_folder = external_drive + "Datos_crisis\Processed_Tensors\";
if ~exist(output_folder, 'dir')
    mkdir(output_folder);
end

%% PREPROCESAMIENTO Y GUARDADO INCREMENTAL
fprintf('========================================\n');
fprintf('Iniciando preprocesamiento optimizado\n');
fprintf('========================================\n');

% Metadata para rastrear todos los archivos
metadata = struct();
metadata.subjects = [];
metadata.recordings = {};
metadata.num_windows = [];
metadata.num_seizure_windows = [];
metadata.fs = [];
metadata.channels = [];
metadata.time_window = 3; % segundos

file_counter = 0; % Contador global de archivos

for s = 1:size(Folder_list,1)
    fprintf('\n[SUJETO %d/%d] Procesando...\n', s, size(Folder_list,1));
    tsubject_init = tic;
    
    num_recordings = size(edf_files.('Subject' + string(s)),1);
    
    for d = 1:num_recordings
        trecord_init = tic;
        file_counter = file_counter + 1;
        
        fprintf('  └─ Grabación %d/%d... ', d, num_recordings);
        
        try
            %% 1.2. Extracción de señales EEG
            edf_path = fullfile(path, Folder_list(s), edf_files.('Subject' + string(s))(d,1));
            edf_data = edfread(edf_path);
            EEG_signals = cell2mat(table2array(edf_data(:,1:19)));
            clear edf_data
            
            edf_info = edfinfo(edf_path);
            fs = edf_info.NumSamples(1);
            channels = edf_info.SignalLabels(1:19);
            
            %% 2. PREPROCESAMIENTO: Filtro
            EEG_filter_signals = conditioningFilter(0.5, 6, 50.2, 49.8, fs, EEG_signals);
            clear EEG_signals
            
            %% 2.1. Configuración ventaneo
            time_window = 3;  % segundos
            time_signal = size(EEG_filter_signals,1) / fs;
            number_window = floor(time_signal / time_window);
            interval = cell2mat(matrix_intervals(d,s));
            
            % PRE-ALOCAR tensor con tamaño exacto (CRÍTICO para eficiencia)
            windows_tensor = zeros(number_window, fs*time_window, 19, 'single'); % Usar single para ahorrar memoria
            labels = zeros(number_window, 1, 'uint8'); % uint8 suficiente para 0/1
            
            window_begin = 0;
            window_end = 0;
            
            for p = 1:number_window
                window_begin = window_end + 1;
                window_end = (time_window * p) * fs;
                
                %% 2.2. Etiquetado
                seizure_flag = 0;
                for g = 1:size(interval,1)
                    if (((interval(g,1)*fs <= window_begin) && (window_begin <= interval(g,2)*fs)) ...
                       || ((interval(g,1)*fs <= window_end) && (window_end <= interval(g,2)*fs)))
                        seizure_flag = 1;
                        break; % Optimización: salir al encontrar crisis
                    end
                end
                
                %% 2.3. Eliminación de la media
                window_EEG = EEG_filter_signals(window_begin:window_end, :);
                window_EEG = window_EEG - mean(window_EEG, 1); % Más eficiente
                
                % Guardar en tensor pre-alocado
                windows_tensor(p, :, :) = window_EEG;
                labels(p) = seizure_flag;
            end
            
            clear EEG_filter_signals window_EEG % Liberar memoria inmediatamente
            
            %% 3. GUARDAR ARCHIVO INDIVIDUAL
            filename = sprintf('subject_%03d_recording_%03d.mat', s, d);
            output_path = fullfile(output_folder, filename);
            
            % Guardar con compresión para ahorrar espacio
            save(output_path, 'windows_tensor', 'labels', 'fs', 'channels', '-v7.3');
            
            % Actualizar metadata
            metadata.subjects(file_counter) = s;
            metadata.recordings{file_counter} = filename;
            metadata.num_windows(file_counter) = number_window;
            metadata.num_seizure_windows(file_counter) = sum(labels);
            metadata.fs(file_counter) = fs;
            metadata.channels{file_counter} = channels;
            
            fprintf('OK (%.1fs) | Ventanas: %d | Crisis: %d\n', ...
                    toc(trecord_init), number_window, sum(labels));
            
        catch ME
            fprintf('ERROR: %s\n', ME.message);
            continue;
        end
        
    end
    
    fprintf('[SUJETO %d COMPLETADO] Tiempo: %.2f s\n', s, toc(tsubject_init));
end

%% 4. GUARDAR METADATA GLOBAL
metadata_path = fullfile(output_folder, 'metadata.mat');
save(metadata_path, 'metadata', '-v7.3');

fprintf('\n========================================\n');
fprintf('PREPROCESAMIENTO COMPLETADO\n');
fprintf('========================================\n');
fprintf('Total archivos procesados: %d\n', file_counter);
fprintf('Total ventanas: %d\n', sum(metadata.num_windows));
fprintf('Total ventanas con crisis: %d\n', sum(metadata.num_seizure_windows));
fprintf('Datos guardados en: %s\n', output_folder);
fprintf('========================================\n');

%%
%% SCRIPT PARA RECONSTRUIR METADATA
% Reconstruye el archivo metadata.mat leyendo los archivos procesados

clear all, clc

%% Configuración
data_folder = "E:\Datos_crisis\Processed_Tensors\";

fprintf('========================================\n');
fprintf('RECONSTRUYENDO METADATA\n');
fprintf('========================================\n\n');

%% Buscar todos los archivos procesados
file_pattern = fullfile(data_folder, 'subject_*.mat');
all_files = dir(file_pattern);

if isempty(all_files)
    error('No se encontraron archivos procesados en: %s', data_folder);
end

fprintf('Archivos encontrados: %d\n', length(all_files));
fprintf('Procesando...\n\n');

%% Inicializar estructura metadata
metadata = struct();
metadata.subjects = [];
metadata.recordings = {};
metadata.num_windows = [];
metadata.num_seizure_windows = [];
metadata.fs = [];
metadata.channels = {};
metadata.time_window = 3; % segundos

%% Procesar cada archivo
tic;
for i = 1:length(all_files)
    filename = all_files(i).name;
    filepath = fullfile(data_folder, filename);
    
    % Mostrar progreso cada 10 archivos
    if mod(i, 10) == 0
        fprintf('  Procesado %d/%d archivos (%.1f%%)\n', ...
            i, length(all_files), 100*i/length(all_files));
    end
    
    try
        % Extraer número de sujeto y grabación del nombre del archivo
        % Formato esperado: subject_XXX_recording_YYY.mat
        tokens = regexp(filename, 'subject_(\d+)_recording_(\d+)', 'tokens');
        
        if ~isempty(tokens)
            subject_num = str2double(tokens{1}{1});
            recording_num = str2double(tokens{1}{2});
        else
            warning('No se pudo extraer información del nombre: %s', filename);
            continue;
        end
        
        % Cargar archivo para obtener información
        data = load(filepath, 'labels', 'fs', 'channels');
        
        % Obtener dimensiones sin cargar windows_tensor completo
        info = whos('-file', filepath, 'windows_tensor');
        if ~isempty(info)
            num_windows = info.size(1);
        else
            % Si no encuentra windows_tensor, cargar el archivo
            temp = load(filepath);
            if isfield(temp, 'windows_tensor')
                num_windows = size(temp.windows_tensor, 1);
            else
                warning('No se encontró windows_tensor en: %s', filename);
                continue;
            end
        end
        
        % Guardar en metadata
        metadata.subjects(i) = subject_num;
        metadata.recordings{i} = filename;
        metadata.num_windows(i) = num_windows;
        metadata.num_seizure_windows(i) = sum(data.labels);
        metadata.fs(i) = data.fs;
        metadata.channels{i} = data.channels;
        
    catch ME
        warning('Error procesando %s: %s', filename, ME.message);
        continue;
    end
end

fprintf('\n✓ Procesamiento completado en %.2f segundos\n\n', toc);

%% Verificar y limpiar datos vacíos
valid_idx = ~cellfun(@isempty, metadata.recordings);
metadata.subjects = metadata.subjects(valid_idx);
metadata.recordings = metadata.recordings(valid_idx);
metadata.num_windows = metadata.num_windows(valid_idx);
metadata.num_seizure_windows = metadata.num_seizure_windows(valid_idx);
metadata.fs = metadata.fs(valid_idx);
metadata.channels = metadata.channels(valid_idx);

%% Guardar metadata
metadata_path = fullfile(data_folder, 'metadata.mat');
save(metadata_path, 'metadata', '-v7.3');

fprintf('========================================\n');
fprintf('METADATA RECONSTRUIDA EXITOSAMENTE\n');
fprintf('========================================\n');
fprintf('Archivo guardado en: %s\n\n', metadata_path);

%% Mostrar estadísticas
fprintf('ESTADÍSTICAS DEL DATASET:\n');
fprintf('----------------------------------------\n');
fprintf('Total de archivos procesados: %d\n', length(metadata.recordings));
fprintf('Total de sujetos: %d\n', length(unique(metadata.subjects)));
fprintf('Total de ventanas: %d\n', sum(metadata.num_windows));
fprintf('Total ventanas con crisis: %d\n', sum(metadata.num_seizure_windows));
fprintf('Porcentaje de crisis: %.4f%%\n', ...
    100*sum(metadata.num_seizure_windows)/sum(metadata.num_windows));
fprintf('Frecuencia de muestreo: %d Hz\n', metadata.fs(1));
fprintf('----------------------------------------\n\n');

%% Verificar que todos los pacientes estén presentes
expected_subjects = 1:42;
processed_subjects = unique(metadata.subjects);
missing_subjects = setdiff(expected_subjects, processed_subjects);

if isempty(missing_subjects)
    fprintf('✓ Todos los 42 pacientes están presentes\n\n');
else
    fprintf('⚠ ADVERTENCIA: Pacientes faltantes: %s\n\n', num2str(missing_subjects));
end

%% Mostrar distribución por paciente
fprintf('DISTRIBUCIÓN POR PACIENTE:\n');
fprintf('----------------------------------------\n');
fprintf('Sujeto | Grabaciones | Total Ventanas | Con Crisis\n');
fprintf('-------|-------------|----------------|------------\n');

for s = unique(metadata.subjects)
    idx = metadata.subjects == s;
    num_recordings = sum(idx);
    total_windows = sum(metadata.num_windows(idx));
    total_seizures = sum(metadata.num_seizure_windows(idx));
    
    fprintf('  %2d   |     %2d      |     %6d     |   %5d\n', ...
        s, num_recordings, total_windows, total_seizures);
end
fprintf('----------------------------------------\n');

fprintf('\n✓ ¡Listo! Ya puedes usar el archivo metadata.mat\n');