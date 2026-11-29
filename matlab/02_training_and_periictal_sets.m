%% ==================================================================
%  REGENERACION DE DATOS - SeizeIT1
%  ------------------------------------------------------------------
%  Una sola pasada sobre Processed_Tensors produce tres conjuntos:
%
%    A) Datos_Train_v2     entrenamiento, con etiquetas a1 Y a2 en el
%                          mismo archivo, negativos peri-ictales, y los
%                          INDICES ORIGINALES de cada ventana
%    B) Datos_PeriIctal    +-60 min alrededor de cada crisis, los 42
%                          sujetos, en int16 -> evaluacion por evento
%    C) Datos_Aleatorias   3 h por paciente lejos de crisis.
%                          NO SE USA EN LA TESIS: reemplazada por
%                          03_seizure_free_hours.m (36 h por paciente).
%
%  Nota: aqui solo se seleccionan las ventanas que se guardan. Las
%  etiquetas finales (solo experto 1, con exclusiones postictales y de
%  crisis sin final valido) se construyen en notebooks/01_data_loading.ipynb.
%
%  Correr por secciones (Ctrl+Enter). La seccion 3 es la larga.
%  ==================================================================

%% 0. CONFIGURACION
clear; clc;

RUTA_PROC = 'E:\Datos_crisis\Processed_Tensors\';
RUTA_CSV  = 'E:\Datos_crisis\anotaciones_crisis.csv';
SAL_TRAIN = 'E:\Datos_crisis\Datos_Train_v2\';
SAL_PERI  = 'E:\Datos_crisis\Datos_PeriIctal\';
SAL_RAND  = 'E:\Datos_crisis\Datos_Aleatorias\';

FS        = 250;          % Hz
VENT_S    = 3;            % segundos por ventana
MUESTRAS  = FS * VENT_S;  % 750
N_CAN     = 19;

MARGEN_PERI = 1200;   % ventanas a cada lado de la crisis = 60 min  (salida B)
MARGEN_NEG  = 40;     % ventanas peri-ictales que entran al train   = 120 s
RATIO       = 20;     % negativos : positivos en el entrenamiento
FRAC_PERI   = 0.5;    % de esos negativos, cuantos son peri-ictales
NEG_SIN_CRISIS = 200; % negativos por grabacion que no tiene crisis
HORAS_RAND  = 3;      % horas aleatorias por paciente               (salida C)
DIST_RAND   = 1200;   % esas horas, a mas de 60 min de cualquier crisis

% La crisis de 1493 s de P_ID54 (sujeto 16, grabacion 13): su tiempo final
% es exactamente el doble del inicial y supera el maximo publicado (695 s).
EXCLUIR_CRISIS = {'subject_016_recording_013.mat'};

rng(42);
for d = {SAL_TRAIN, SAL_PERI, SAL_RAND}
    if ~exist(d{1}, 'dir'), mkdir(d{1}); end
end
fprintf('Configuracion lista.\n');


%% 1. ANOTACIONES: reparar las 12 crisis con fin "None"
T = readtable(RUTA_CSV, 'TextType', 'string');

% Robustez: si alguna columna numerica llego como texto, convertirla
for c = ["start_s" "end_s" "seizure_num" "expert" "fin_invalido" "subject_idx" "recording"]
    if ~isnumeric(T.(c)), T.(c) = str2double(string(T.(c))); end
end

A1 = T(T.expert == 1, :);
A2 = T(T.expert == 2, :);

n  = height(A1);
CR = table('Size', [n 7], ...
    'VariableTypes', {'string','double','double','double','double','logical','logical'}, ...
    'VariableNames', {'mat_file','ini_a1','fin_a1','ini_a2','fin_a2','reparada','excluida'});

for i = 1:n
    r = A1(i,:);
    j = find(A2.mat_file == r.mat_file & A2.seizure_num == r.seizure_num, 1);

    fin_a1 = r.end_s;  rep = false;
    if r.fin_invalido == 1
        fin_a1 = A2.end_s(j);      % reparada: inicio del a1, fin del a2
        rep    = true;
    end

    CR.mat_file(i) = r.mat_file;
    CR.ini_a1(i)   = r.start_s;      CR.fin_a1(i) = fin_a1;
    CR.ini_a2(i)   = A2.start_s(j);  CR.fin_a2(i) = A2.end_s(j);
    CR.reparada(i) = rep;
    CR.excluida(i) = any(strcmp(r.mat_file, EXCLUIR_CRISIS));
end

fprintf('\nCrisis cargadas   : %d\n', height(CR));
fprintf('  reparadas       : %d  (fin "None" -> fin del anotador 2)\n', sum(CR.reparada));
fprintf('  excluidas       : %d  (valor atipico de 1493 s)\n', sum(CR.excluida));
d_a1 = CR.fin_a1(~CR.excluida) - CR.ini_a1(~CR.excluida);
fprintf('  duracion a1     : mediana %.0f s | max %.0f s\n', median(d_a1), max(d_a1));
fprintf('  duracion a2     : mediana %.0f s\n', median(CR.fin_a2 - CR.ini_a2));

CR = CR(~CR.excluida, :);   % la atipica no entra a ninguna salida


%% 2. INVENTARIO de grabaciones
archivos = dir(fullfile(RUTA_PROC, 'subject_*.mat'));
fprintf('\nGrabaciones encontradas: %d  (esperado 458)\n', numel(archivos));

info = struct('nombre', {}, 'n_vent', {}, 'n_crisis', {});
for k = 1:numel(archivos)
    w = whos('-file', fullfile(RUTA_PROC, archivos(k).name), 'windows_tensor');
    info(k).nombre   = archivos(k).name;
    info(k).n_vent   = w.size(1);
    info(k).n_crisis = sum(CR.mat_file == string(archivos(k).name));
end
fprintf('Ventanas totales      : %d\n', sum([info.n_vent]));
fprintf('Grabaciones con crisis: %d\n', sum([info.n_crisis] > 0));


%% 3. PASADA PRINCIPAL -> salidas A y B    (LA LARGA: 1-2 horas)
meta_train = struct('archivo',{},'n_vent',{},'n_pos_a1',{},'n_pos_a2',{}, ...
                    'n_peri',{},'n_rand',{});
meta_peri  = struct('archivo',{},'origen',{},'n_vent',{},'w_ini_orig',{}, ...
                    'ini_a1_rel',{},'fin_a1_rel',{},'ini_a2_rel',{}, ...
                    'fin_a2_rel',{},'escala',{});
t_ini = tic;

for k = 1:numel(info)
    nombre = info(k).nombre;
    nv     = info(k).n_vent;

    % --- intervalos de esta grabacion -----------------------------
    sel    = CR.mat_file == string(nombre);
    iv_a1  = [CR.ini_a1(sel) CR.fin_a1(sel)];
    iv_a2  = [CR.ini_a2(sel) CR.fin_a2(sel)];
    lab_a1 = etiquetar(nv, iv_a1, VENT_S);
    lab_a2 = etiquetar(nv, iv_a2, VENT_S);

    % --- UNA sola lectura del disco, todo a memoria ----------------
    % matfile no admite indices dispersos; ademas cargar una vez y
    % usar para las dos salidas evita leer el mismo archivo dos veces.
    S     = load(fullfile(RUTA_PROC, nombre), 'windows_tensor');
    X_all = S.windows_tensor;          % (nv, 750, 19) single
    clear S

    % =============== SALIDA A: entrenamiento ======================
    pos = find(lab_a1 | lab_a2);      % union: maxima flexibilidad aguas abajo

    if isempty(pos)
        idx_peri = [];
        idx_rand = sort(randperm(nv, min(NEG_SIN_CRISIS, nv)))';
    else
        cerca = false(nv, 1);
        for q = pos'
            cerca(max(1, q-MARGEN_NEG) : min(nv, q+MARGEN_NEG)) = true;
        end
        peri  = find(cerca  & ~(lab_a1 | lab_a2));
        resto = find(~cerca & ~(lab_a1 | lab_a2));

        n_neg  = RATIO * numel(pos);
        n_peri = min(numel(peri),  round(FRAC_PERI * n_neg));
        n_rnd  = min(numel(resto), n_neg - n_peri);

        idx_peri = peri( sort(randperm(numel(peri),  n_peri)));
        idx_rand = resto(sort(randperm(numel(resto), n_rnd )));
    end

    idx = sort([pos; idx_peri; idx_rand]);
    if ~isempty(idx)
        X = X_all(idx, :, :);                  % <-- indexado libre en memoria
        guardar_train(fullfile(SAL_TRAIN, nombre), X, ...
            lab_a1(idx), lab_a2(idx), int32(idx), nombre, nv, FS);

        meta_train(end+1) = struct('archivo', nombre, 'n_vent', numel(idx), ...
            'n_pos_a1', sum(lab_a1(idx)), 'n_pos_a2', sum(lab_a2(idx)), ...
            'n_peri', numel(idx_peri), 'n_rand', numel(idx_rand));  %#ok<SAGROW>
        clear X
    end

    % =============== SALIDA B: peri-ictal =========================
    idx_cr = find(sel);
    for c = 1:numel(idx_cr)
        p1 = max(1,  floor(CR.ini_a1(idx_cr(c))/VENT_S) + 1 - MARGEN_PERI);
        p2 = min(nv, ceil( CR.fin_a1(idx_cr(c))/VENT_S)     + MARGEN_PERI);

        Bs  = X_all(p1:p2, :, :);              % single, sin copia a double
        esc = 32000 / double(max(abs(Bs(:))));
        Bq  = int16(Bs * single(esc));

        nom_out = sprintf('%s_sz%02d.mat', erase(nombre, '.mat'), c);
        guardar_peri(fullfile(SAL_PERI, nom_out), Bq, esc, ...
            lab_a1(p1:p2), lab_a2(p1:p2), int32(p1), nombre, FS);

        meta_peri(end+1) = struct('archivo', nom_out, 'origen', nombre, ...
            'n_vent', p2-p1+1, 'w_ini_orig', p1, ...
            'ini_a1_rel', CR.ini_a1(idx_cr(c)) - (p1-1)*VENT_S, ...
            'fin_a1_rel', CR.fin_a1(idx_cr(c)) - (p1-1)*VENT_S, ...
            'ini_a2_rel', CR.ini_a2(idx_cr(c)) - (p1-1)*VENT_S, ...
            'fin_a2_rel', CR.fin_a2(idx_cr(c)) - (p1-1)*VENT_S, ...
            'escala', esc);  %#ok<SAGROW>
        clear Bs Bq
    end

    clear X_all                                % liberar antes de la siguiente

    if mod(k, 25) == 0
        tr = toc(t_ini);
        fprintf('  [%3d/%3d]  %5.1f min transcurridos  |  ETA %5.1f min\n', ...
                k, numel(info), tr/60, tr/60*(numel(info)-k)/k);
    end
end
fprintf('\nPasada principal: %.1f min\n', toc(t_ini)/60);
%% 4. SALIDA C: horas aleatorias lejos de crisis
sujetos   = unique(cellfun(@(s) str2double(s(9:11)), {info.nombre}));
VENT_HORA = 3600 / VENT_S;    % 1200
meta_rand = struct('archivo',{},'origen',{},'w_ini_orig',{},'n_vent',{},'escala',{});
t_ini = tic;

for s = sujetos
    pref   = sprintf('subject_%03d_', s);
    idx_gr = find(startsWith({info.nombre}, pref));
    horas  = 0;  intentos = 0;

    while horas < HORAS_RAND && intentos < 60
        intentos = intentos + 1;
        k  = idx_gr(randi(numel(idx_gr)));
        nv = info(k).n_vent;
        if nv < VENT_HORA + 2*DIST_RAND, continue; end

        p1 = randi(nv - VENT_HORA + 1);
        p2 = p1 + VENT_HORA - 1;

        % rechazar si cae a menos de DIST_RAND ventanas de alguna crisis
        sel = CR.mat_file == string(info(k).nombre);
        choca = false;
        ini_v = floor(CR.ini_a1(sel)/VENT_S) + 1;
        fin_v = ceil( CR.fin_a1(sel)/VENT_S);
        for z = 1:numel(ini_v)
            if p1 <= fin_v(z) + DIST_RAND && ini_v(z) - DIST_RAND <= p2
                choca = true; break
            end
        end
        if choca, continue; end

        m   = matfile(fullfile(RUTA_PROC, info(k).nombre));
        B   = double(m.windows_tensor(p1:p2, :, :));
        esc = 32000 / max(abs(B(:)));
        Bq  = int16(B * esc);

        nom_out = sprintf('%s_rand%d.mat', erase(info(k).nombre,'.mat'), horas+1);
        guardar_rand(fullfile(SAL_RAND, nom_out), Bq, esc, int32(p1), info(k).nombre, FS);

        meta_rand(end+1) = struct('archivo', nom_out, 'origen', info(k).nombre, ...
            'w_ini_orig', p1, 'n_vent', VENT_HORA, 'escala', esc);  %#ok<SAGROW>
        horas = horas + 1;
        clear B Bq
    end
    fprintf('  sujeto %2d: %d h extraidas (%d intentos)\n', s, horas, intentos);
end
fprintf('\nHoras aleatorias: %.1f min\n', toc(t_ini)/60);


%% 5. METADATA Y RESUMEN
MT = struct2table(meta_train);
MP = struct2table(meta_peri);
MR = struct2table(meta_rand);
writetable(MT, fullfile(SAL_TRAIN, 'metadata_train.csv'));
writetable(MP, fullfile(SAL_PERI,  'metadata_periictal.csv'));
writetable(MR, fullfile(SAL_RAND,  'metadata_aleatorias.csv'));

tam = @(d) sum([dir(fullfile(d,'*.mat')).bytes]) / 1e9;

fprintf('\n==================================================\n');
fprintf('A) ENTRENAMIENTO\n');
fprintf('   grabaciones : %d\n',      height(MT));
fprintf('   ventanas    : %d\n',      sum(MT.n_vent));
fprintf('   positivas a1: %d\n',      sum(MT.n_pos_a1));
fprintf('   positivas a2: %d\n',      sum(MT.n_pos_a2));
fprintf('   peri-ictales: %d\n',      sum(MT.n_peri));
fprintf('   tamano      : %.1f GB\n', tam(SAL_TRAIN));
fprintf('\nB) PERI-ICTAL\n');
fprintf('   bloques     : %d  (uno por crisis)\n', height(MP));
fprintf('   horas       : %.1f\n',    sum(MP.n_vent)*VENT_S/3600);
fprintf('   tamano      : %.1f GB\n', tam(SAL_PERI));
fprintf('\nC) ALEATORIAS\n');
fprintf('   bloques     : %d\n',      height(MR));
fprintf('   horas       : %.1f\n',    sum(MR.n_vent)*VENT_S/3600);
fprintf('   tamano      : %.1f GB\n', tam(SAL_RAND));
fprintf('\n   TOTAL A SUBIR: %.1f GB\n', tam(SAL_TRAIN)+tam(SAL_PERI)+tam(SAL_RAND));
fprintf('==================================================\n');

%%
for d = {'Processed_Tensors','Datos_Undersampled','Datos_Val_Test_Natural'}
    r = fullfile('E:\Datos_crisis', d{1});
    fprintf('%-26s %4d archivos\n', d{1}, numel(dir(fullfile(r,'*.mat'))));
end


%% ---------------- funciones locales ----------------
function lab = etiquetar(n_vent, intervalos, vent_s)
% Ventana p cubre [(p-1)*vent_s, p*vent_s). Solapa con [ini,fin] si
%   (p-1)*vent_s < fin   y   ini < p*vent_s
% => p en [floor(ini/vent_s)+1 , ceil(fin/vent_s)]
%
% Este es el test de solapamiento CORRECTO. El pipeline original usaba
% una condicion sobre los bordes de la ventana que (a) perdia crisis mas
% cortas que una ventana y (b) anadia una ventana extra cuando el inicio
% caia en un multiplo exacto de 3 s.
    lab = zeros(n_vent, 1, 'uint8');
    for g = 1:size(intervalos, 1)
        ini = intervalos(g,1);  fin = intervalos(g,2);
        if isnan(ini) || isnan(fin) || fin <= ini, continue; end
        p1 = max(1,      floor(ini/vent_s) + 1);
        p2 = min(n_vent, ceil( fin/vent_s));
        if p2 >= p1, lab(p1:p2) = 1; end
    end
end

function guardar_train(ruta, X, lab_a1, lab_a2, idx_orig, origen, n_vent_orig, fs)
    windows_tensor        = X;             %#ok<NASGU>
    labels_a1             = lab_a1;        %#ok<NASGU>
    labels_a2             = lab_a2;        %#ok<NASGU>
    indices_originales    = idx_orig;      %#ok<NASGU>
    grabacion_origen      = origen;        %#ok<NASGU>
    n_ventanas_originales = n_vent_orig;   %#ok<NASGU>
    frecuencia            = fs;            %#ok<NASGU>
    save(ruta, 'windows_tensor','labels_a1','labels_a2','indices_originales', ...
               'grabacion_origen','n_ventanas_originales','frecuencia','-v7.3');
end

function guardar_peri(ruta, Bq, esc, lab_a1, lab_a2, w_ini, origen, fs)
    tensor_int16             = Bq;         %#ok<NASGU>
    escala                   = esc;        %#ok<NASGU>
    labels_a1                = lab_a1;     %#ok<NASGU>
    labels_a2                = lab_a2;     %#ok<NASGU>
    ventana_inicial_original = w_ini;      %#ok<NASGU>
    grabacion_origen         = origen;     %#ok<NASGU>
    frecuencia               = fs;         %#ok<NASGU>
    save(ruta, 'tensor_int16','escala','labels_a1','labels_a2', ...
               'ventana_inicial_original','grabacion_origen','frecuencia','-v7.3');
end

function guardar_rand(ruta, Bq, esc, w_ini, origen, fs)
    tensor_int16             = Bq;         %#ok<NASGU>
    escala                   = esc;        %#ok<NASGU>
    ventana_inicial_original = w_ini;      %#ok<NASGU>
    grabacion_origen         = origen;     %#ok<NASGU>
    frecuencia               = fs;         %#ok<NASGU>
    save(ruta, 'tensor_int16','escala','ventana_inicial_original', ...
               'grabacion_origen','frecuencia','-v7.3');
end
%%
% Las tres carpetas de salida deberian NO existir todavia
for d = {'Datos_Train_v2','Datos_PeriIctal','Datos_Aleatorias'}
    r = fullfile('E:\Datos_crisis', d{1});
    if exist(r,'dir')
        n = numel(dir(fullfile(r,'*.mat')));
        fprintf('OJO: %s ya existe con %d archivos .mat\n', d{1}, n);
    else
        fprintf('OK : %s no existe, se creara nueva\n', d{1});
    end
end

% Y confirmar que las de siempre siguen intactas
for d = {'Processed_Tensors','Datos_Undersampled','Datos_Val_Test_Natural'}
    r = fullfile('E:\Datos_crisis', d{1});
    fprintf('     %-24s %4d archivos\n', d{1}, numel(dir(fullfile(r,'*.mat'))));
end

%%
d = java.io.File('E:\');
fprintf('Libre en E: %.1f GB\n', d.getFreeSpace()/1e9);