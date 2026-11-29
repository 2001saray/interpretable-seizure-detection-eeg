%% ---------------------------- conditioningFilter ------------------------------ %%
% Function %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%                                                                                  %
%   conditioningFilter( FpHigh, order, Fpstop_1, Fpstop_2, fs, EEG_signals )       %
%                                                                                  %
%   Retorna: filter_out                                                            %
%                                                                                  %
%   Propósito: Ésta función se encarga de recrear el comportamiento de dos tipos   %
%              de filtro por separado, el primero de ellos es un filtro de tipo    %
%              pasa-altas, en donde, a partir de los coeficientes, modifica el     %
%              comportamiento de las señales utilizando la función filtfilt para   %
%              corregir el desfase. La salida de dicho filtro actúa como la        %
%              entrada al siguiente filtro rechazabanda que ejecuta lo mismo,      %
%              dando como resultados las señales EEG de los 19 canales pero con    %
%              sus componentes de frecuencia atenuadas. La función recibe como     %
%              parámetros las frecuencias de corte, el orden del filtro, la        %
%              frecuencia de muestreo y la señal de entrada.                       %                                                          %
%                                                                                  %
%   Registro de Revisiones (Proceso de Depuración):                                %
%                                                                                  %
%   FECHA           RESPONSABLE                         COMENTARIOS                %
% -------------------------------------------------------------------------------- %
%   Aug 08/2023     Saray Andrea Isaza Vides            Implementación final       %
%   Aug 08/2023     Diego Alejandro López Rodríguez     Implementación final       %
%                                                                                  %
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

function filter_out = conditioningFilter(FpHigh,order,Fpstop_1,Fpstop_2,fs,EEG_signals)
%Pasaaltas
Wn_high = [FpHigh/(fs/2)]; 
[num_h den_h] = butter(order,Wn_high, 'high');
EEG_filter_1 = filtfilt(num_h, den_h, EEG_signals);

% Rechazabanda
Wn_stop = [Fpstop_2/(fs/2) Fpstop_1/(fs/2)];
[num_s den_s] = butter(order,Wn_stop,'stop');
filter_out = filtfilt(num_s, den_s, EEG_filter_1);
end
% -------------------------------------------------------------------------------- %