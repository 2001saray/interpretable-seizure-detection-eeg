# Interpretable epileptic seizure detection in scalp EEG

Code for the Master's thesis in Bioengineering *"Detección de crisis epilépticas
mediante el uso de modelos interpretables de aprendizaje automático"*
(Pontificia Universidad Javeriana, 2026).

**Author:** Saray Andrea Isaza Vides
**Supervisor:** Alexander Caicedo Dorado, Ph.D.
**Co-supervisor:** Catalina Alvarado Rojas, Ph.D.

## Description

A convolutional neural network is trained that keeps the 19 input electrodes
separate, so that its decisions can be linked to regions of the scalp. Each
patient's signals are normalized with their own amplitude scale. The model is
evaluated on patients not seen during training and on continuous recordings
(seizures detected and false alarms per day). Its decisions are explained with
Grad-CAM, and the explanations are validated with a randomization test, an
electrode deletion test, a frequency-band analysis and a comparison with the
hemisphere annotated by the neurologist.

## Main results

- 58.0% of seizures detected (98 of 169) with 2.9 false alarms per day,
  evaluated on 42 patients not seen during training and 1,712 h of continuous EEG.
- Patient-wise normalization doubled the sensitivity compared with a common
  scale (29% → 58%).
- Grad-CAM agreed with the annotated hemisphere in 68.4% of the lateralized
  seizures (p = 2.7 × 10⁻⁶).

## Data

This work uses the **SeizeIT1** dataset (KU Leuven), which has restricted access.
The data **are not included** in this repository and may not be redistributed.
More information in the KU Leuven data repository: https://doi.org/10.48804/P5Q0OJ

## Structure

```
matlab/      Preprocessing and creation of the datasets
notebooks/   Labels, training, evaluation and interpretability (Python)
```

## Order of execution

**MATLAB**
1. `01_preprocessing.m`: filtering (0.5 Hz high-pass and 49.8–50.2 Hz notch),
   3-s windows and mean removal.
2. `02_training_and_periictal_sets.m`: training set and peri-ictal blocks
   (±60 min around each seizure).
3. `03_seizure_free_hours.m`: 36 seizure-free hours per patient, to measure
   false alarms.

Auxiliary functions: `conditioningFilter.m`, `getSeizureIntervals.m`, `sortFiles.m`.

**Python (notebooks)**
1. `01_data_loading`: loading of windows and labels (expert 1, with exclusions).
2. `02_training`: 7-fold training with patient-wise normalization.
3. `03_interpretability`: Grad-CAM and validation of the explanations.
4. `04_event_probabilities`: seizure probability on the continuous recordings.
5. `05_event_metrics`: sensitivity and false alarms per day.

Comparisons: `02b_training_global_norm` and `04b_event_probabilities_global_norm`
(global normalization), and `04c_event_probabilities_new_patient` (scale estimated
from 12 hours, as for a new patient).

## Notes

- The notebooks were run on Kaggle. The paths (`/kaggle/input/...`) must be
  adjusted to the local location of the data.
- In the code, folds are numbered from 0 to 6 (patient number modulo 7);
  in the thesis, they are numbered from 1 to 7.
- Outputs showing EEG signals of individual patients were removed from the
  notebooks.

## Requirements

- **Python:** numpy, pandas, h5py, torch, scikit-learn, matplotlib.
- **MATLAB:** Signal Processing Toolbox (`butter`, `filtfilt`, `edfread`).

## Credits

The functions `conditioningFilter.m`, `getSeizureIntervals.m` and `sortFiles.m`
were developed together with Diego Alejandro López Rodríguez (2023).

## License

All rights reserved. Use, copying or modification of this code requires
permission from the authors.