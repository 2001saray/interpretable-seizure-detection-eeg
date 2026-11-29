%% ==================================================================
%  RANDOM HOURS v3 - seizure-free hours for false-alarm evaluation
%  ------------------------------------------------------------------
%  Regenerates ONLY output C (hours far from seizures), with the same
%  number of hours for every patient: 36 h, the largest amount that
%  ALL 42 patients have available (patient 33 has 36 h).
%
%  Why: false alarms are rare events. With 3 h per patient fewer than
%  one false alarm is expected, so the measured rate is mostly noise.
%  With 36 h per patient (1512 h in total) the rate is far more stable,
%  and every patient weighs the same in the global rate.
%
%  Changes with respect to v2:
%    1. HORAS_RAND = 36 (was 12).
%    2. ALL seizures are avoided, including the atypical 1493-s one.
%       (v2 dropped it from the list, so its surroundings were not
%       protected and a "random" hour could fall on top of it.)
%    3. Seizures with an invalid end are avoided up to the furthest of
%       two ends: expert 2's end, or onset + longest published seizure.
%    4. The free-space check uses the actual number of hours.
%
%  It DOES NOT DELETE OR MODIFY ANYTHING. It writes to a NEW folder:
%      E:\Datos_crisis\Datos_Aleatorias_v3\
%  Output format is IDENTICAL to v1 and v2.
%
%  Run section by section (Ctrl+Enter). Section 3 is the long one.
%  ==================================================================

%% 0. SETTINGS AND CHECKS
clear; clc;

RUTA_PROC = 'E:\Datos_crisis\Processed_Tensors\';
RUTA_CSV  = 'E:\Datos_crisis\anotaciones_crisis.csv';
SAL_RAND  = 'E:\Datos_crisis\Datos_Aleatorias_v3\';     % <-- NEW folder

FS       = 250;           % sampling rate (Hz)
VENT_S   = 3;             % window length (s)
N_CAN    = 19;            % electrodes

HORAS_RAND = 36;          % hours per patient (max available for ALL patients)
DIST_RAND  = 1200;        % 1200 windows = 60 min away from any seizure
VENT_HORA  = 3600 / VENT_S;   % 1200 windows = 1 hour
MAX_DUR_S  = 695;         % longest published seizure duration (s)

EXCLUIR_CRISIS = {};      % to AVOID zones we keep ALL seizures, atypical included

rng(42);

% --- check 1: earlier versions are NOT touched ---------------------
if any(strcmpi(SAL_RAND, {'E:\Datos_crisis\Datos_Aleatorias\', ...
                          'E:\Datos_crisis\Datos_Aleatorias_v2\'}))
    error('Output points to an EARLIER version folder. Aborted.');
end

% --- check 2: free disk space (about 27 MB per hour) ---------------
n_pacientes = 42;
gb_estimado = n_pacientes * HORAS_RAND * 0.027;
libre_gb    = java.io.File('E:\').getFreeSpace() / 1e9;
fprintf('Free space on E:      : %.1f GB\n', libre_gb);
fprintf('Estimated to be written: %.1f GB\n', gb_estimado);
if libre_gb < gb_estimado * 1.3
    error('Not enough space. Lower HORAS_RAND or free some disk.');
end

if ~exist(SAL_RAND, 'dir'), mkdir(SAL_RAND); end
fprintf('\nOutput: %s\nSettings ready.\n', SAL_RAND);


%% 1. ANNOTATIONS: the seizures to stay away from
T = readtable(RUTA_CSV, 'TextType', 'string');
for c = ["start_s" "end_s" "seizure_num" "expert" "fin_invalido" "subject_idx" "recording"]
    if ~isnumeric(T.(c)), T.(c) = str2double(string(T.(c))); end
end
A1 = T(T.expert == 1, :);
A2 = T(T.expert == 2, :);

n  = height(A1);
CR = table('Size', [n 4], ...
    'VariableTypes', {'string','double','double','logical'}, ...
    'VariableNames', {'mat_file','ini_a1','fin_a1','excluida'});

for i = 1:n
    r = A1(i,:);
    fin_a1 = r.end_s;
    if r.fin_invalido == 1
        % End time not trusted: stay away up to the FURTHEST possible end
        j = find(A2.mat_file == r.mat_file & A2.seizure_num == r.seizure_num, 1);
        fin_a2 = NaN;
        if ~isempty(j), fin_a2 = A2.end_s(j); end
        fin_a1 = max([fin_a2, r.start_s + MAX_DUR_S], [], 'omitnan');
    end
    CR.mat_file(i) = r.mat_file;
    CR.ini_a1(i)   = r.start_s;
    CR.fin_a1(i)   = fin_a1;
    CR.excluida(i) = any(strcmp(r.mat_file, EXCLUIR_CRISIS));
end
CR = CR(~CR.excluida, :);
fprintf('\nSeizures to avoid: %d  (expected 182)\n', height(CR));


%% 2. INVENTORY AND CANDIDATE 1-HOUR BLOCKS (writes nothing)
archivos = dir(fullfile(RUTA_PROC, 'subject_*.mat'));
fprintf('Recordings: %d  (expected 458)\n', numel(archivos));

info = struct('nombre', {}, 'n_vent', {});
for k = 1:numel(archivos)
    w = whos('-file', fullfile(RUTA_PROC, archivos(k).name), 'windows_tensor');
    info(k).nombre = archivos(k).name;
    info(k).n_vent = w.size(1);
end

sujetos = unique(cellfun(@(s) str2double(s(9:11)), {info.nombre}));

% SYSTEMATIC enumeration: every 1-hour block lying more than DIST_RAND
% windows away from any seizure, with no overlap between blocks.
PLAN = struct('suj', {}, 'k', {}, 'p1', {});
fprintf('\n%4s %8s %10s %10s\n', 'subj', 'recs', 'h avail', 'h chosen');
fprintf('%s\n', repmat('-', 1, 36));

for s = sujetos
    pref   = sprintf('subject_%03d_', s);
    idx_gr = find(startsWith({info.nombre}, pref));

    cand = struct('k', {}, 'p1', {});
    for kk = idx_gr
        nv = info(kk).n_vent;
        if nv < VENT_HORA, continue; end

        % Forbidden zone: each seizure +- 60 min
        prohibido = false(nv, 1);
        sel   = CR.mat_file == string(info(kk).nombre);
        ini_v = floor(CR.ini_a1(sel) / VENT_S) + 1;
        fin_v = ceil( CR.fin_a1(sel) / VENT_S);
        for z = 1:numel(ini_v)
            a = max(1,  ini_v(z) - DIST_RAND);
            b = min(nv, fin_v(z) + DIST_RAND);
            prohibido(a:b) = true;
        end

        % Free stretches, cut into non-overlapping 1-hour blocks
        d     = diff([0; double(~prohibido); 0]);
        ini_t = find(d ==  1);
        fin_t = find(d == -1) - 1;
        for z = 1:numel(ini_t)
            p = ini_t(z);
            while p + VENT_HORA - 1 <= fin_t(z)
                cand(end+1) = struct('k', kk, 'p1', p);   %#ok<SAGROW>
                p = p + VENT_HORA;
            end
        end
    end

    % Take blocks in turns from each recording (round-robin), so the
    % hours come from different sessions: more variety of noise,
    % electrode impedance and time of day.
    elegidos = struct('k', {}, 'p1', {});
    if ~isempty(cand)
        ks = unique([cand.k]);
        pos = ones(1, numel(ks));
        while numel(elegidos) < HORAS_RAND
            avanzo = false;
            for gi = 1:numel(ks)
                sub = cand([cand.k] == ks(gi));
                if pos(gi) <= numel(sub) && numel(elegidos) < HORAS_RAND
                    elegidos(end+1) = sub(pos(gi));       %#ok<SAGROW>
                    pos(gi) = pos(gi) + 1;
                    avanzo = true;
                end
            end
            if ~avanzo, break; end
        end
    end

    for e = 1:numel(elegidos)
        PLAN(end+1) = struct('suj', s, 'k', elegidos(e).k, ...
                             'p1', elegidos(e).p1);        %#ok<SAGROW>
    end
    fprintf('%4d %8d %10d %10d\n', s, numel(idx_gr), numel(cand), numel(elegidos));
end

h_tot = numel(PLAN);
fprintf('%s\n', repmat('-', 1, 36));
fprintf('TOTAL: %d blocks = %d h   (%.1f h/patient)\n', ...
        h_tot, h_tot, h_tot / numel(sujetos));
fprintf('Estimated size: %.1f GB\n', h_tot * 0.027);
fprintf('\nCheck that "h chosen" is %d for EVERY patient before running section 3.\n', HORAS_RAND);


%% 3. WRITING   (THE LONG ONE: several hours. Start it and leave it.)
%  Resumable: if stopped, run this section again and it skips the
%  blocks that already exist.
meta_rand = struct('archivo',{},'origen',{},'w_ini_orig',{},'n_vent',{},'escala',{});
t_ini = tic;
n_esc = 0;  n_sal = 0;
cont  = containers.Map('KeyType','double','ValueType','double');

for i = 1:numel(PLAN)
    s = PLAN(i).suj;
    if ~isKey(cont, s), cont(s) = 0; end
    cont(s) = cont(s) + 1;

    nom_out = sprintf('%s_rand%02d.mat', erase(info(PLAN(i).k).nombre, '.mat'), cont(s));
    ruta    = fullfile(SAL_RAND, nom_out);

    if exist(ruta, 'file')                       % already written: just log it
        n_sal = n_sal + 1;
        d = load(ruta, 'escala', 'ventana_inicial_original');
        meta_rand(end+1) = struct('archivo', nom_out, ...
            'origen', info(PLAN(i).k).nombre, ...
            'w_ini_orig', double(d.ventana_inicial_original), ...
            'n_vent', VENT_HORA, 'escala', d.escala);      %#ok<SAGROW>
        continue
    end

    p1 = PLAN(i).p1;
    p2 = p1 + VENT_HORA - 1;

    % Read the hour, store it as int16 with its scale factor (to recover: tensor_int16 / escala)
    m   = matfile(fullfile(RUTA_PROC, info(PLAN(i).k).nombre));
    B   = double(m.windows_tensor(p1:p2, :, :));
    esc = 32000 / max(abs(B(:)));
    Bq  = int16(B * esc);

    guardar_rand(ruta, Bq, esc, int32(p1), info(PLAN(i).k).nombre, FS);

    meta_rand(end+1) = struct('archivo', nom_out, ...
        'origen', info(PLAN(i).k).nombre, 'w_ini_orig', p1, ...
        'n_vent', VENT_HORA, 'escala', esc);               %#ok<SAGROW>
    n_esc = n_esc + 1;
    clear B Bq m

    if mod(i, 25) == 0
        tr = toc(t_ini);
        fprintf('  [%4d/%4d]  %6.1f min  |  ETA %6.1f min\n', ...
                i, numel(PLAN), tr/60, tr/60*(numel(PLAN)-i)/max(i,1));
    end
end

fprintf('\nWritten: %d new, %d already existed.  %.1f min\n', ...
        n_esc, n_sal, toc(t_ini)/60);


%% 4. METADATA AND FINAL CHECK
MR = struct2table(meta_rand);
writetable(MR, fullfile(SAL_RAND, 'metadata_aleatorias.csv'));

d_out = dir(fullfile(SAL_RAND, '*.mat'));
gb    = sum([d_out.bytes]) / 1e9;
sujs  = cellfun(@(s) str2double(s(9:11)), {d_out.name});

fprintf('\n==================================================\n');
fprintf('Datos_Aleatorias_v3\n');
fprintf('  blocks       : %d\n',      numel(d_out));
fprintf('  hours        : %d\n',      numel(d_out));
fprintf('  patients     : %d\n',      numel(unique(sujs)));
fprintf('  h per patient: min %d  median %.0f  max %d\n', ...
        min(histcounts(sujs, 0.5:1:42.5)), ...
        median(histcounts(sujs, 0.5:1:42.5)), ...
        max(histcounts(sujs, 0.5:1:42.5)));
fprintf('  size         : %.1f GB\n', gb);
fprintf('==================================================\n');

fprintf('\nCheck that nothing else was touched:\n');
for dd = {'Datos_Aleatorias','Datos_Aleatorias_v2','Datos_PeriIctal','Datos_Train_v2','Processed_Tensors'}
    r = fullfile('E:\Datos_crisis', dd{1});
    fprintf('  %-22s %4d files\n', dd{1}, numel(dir(fullfile(r,'*.mat'))));
end
fprintf('\nIf it adds up (1512 blocks, 36 per patient), upload ONLY Datos_Aleatorias_v3 to Kaggle.\n');


%% ---------------- local functions ----------------
function guardar_rand(ruta, Bq, esc, w_ini, origen, fs)
% Same format as v1 and v2, so the Kaggle code does not change.
    tensor_int16             = Bq;         %#ok<NASGU>
    escala                   = esc;        %#ok<NASGU>
    ventana_inicial_original = w_ini;      %#ok<NASGU>
    grabacion_origen         = origen;     %#ok<NASGU>
    frecuencia               = fs;         %#ok<NASGU>
    save(ruta, 'tensor_int16','escala','ventana_inicial_original', ...
               'grabacion_origen','frecuencia','-v7.3');
end
