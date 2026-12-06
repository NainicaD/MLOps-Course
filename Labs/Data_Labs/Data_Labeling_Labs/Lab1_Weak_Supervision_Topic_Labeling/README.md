# Weakly Supervised Topic Labeling with Snorkel

The purpose of this lab is to practice programmatic data labeling with Snorkel.

The lab labels newsgroup posts into four topics (medicine, space, autos, computer graphics) without hand-labeling the training data. Labeling functions (LFs) vote on each post, Snorkel's `LabelModel` combines the votes, and a text classifier is trained on the resulting labels.

## What the notebook does

1. **Loads data** from four 20 Newsgroups categories (`sci.med`, `sci.space`, `rec.autos`, `comp.graphics`). A 200-post labeled dev set is kept aside for checking the LFs; the training set is treated as unlabeled.
2. **Defines seven LFs:** four keyword LFs (one per topic, built from one factory function), two regex LFs (drug dosages, image file names), and one TextBlob sentiment LF.
3. **Evaluates the LFs** on the dev set with `LFAnalysis` and inspects one LF's mistakes with `get_label_buckets`.
4. **Combines the votes** with majority vote and with the `LabelModel`, and compares their test accuracy.
5. **Trains a classifier** (TF-IDF + logistic regression) on the label model's labels and reports test accuracy.

## Folder contents

```
Lab1_Weak_Supervision_Topic_Labeling/
├── Lab_Weak_Supervision_Topic_Labeling.ipynb
├── README.md
├── .gitignore
├── screenshots/
└── data/            # created on first run, not committed
```

## Setup

Snorkel 0.10.0 requires Python 3.11.

```bash
conda create -n snorkel python=3.11 -y
conda activate snorkel
pip install snorkel==0.10.0 textblob scikit-learn ipykernel "numpy<2" "pandas<3"
python -m ipykernel install --user --name snorkel --display-name "Python (snorkel)"
```

## How to run

1. Open `Lab_Weak_Supervision_Topic_Labeling.ipynb` in VS Code or Jupyter.
2. Select the **Python (snorkel)** kernel.
3. Run all cells in order. The first run downloads the dataset (about 14 MB) into `./data`.

## Expected outputs

- **Section 2:** split sizes and the first few dev posts.
- **Section 4:** an LF summary table (coverage, overlaps, conflicts, correct, incorrect, empirical accuracy), then dev posts the autos keyword LF labels incorrectly.
- **Section 5:** test accuracy for majority vote and for the label model.
- **Section 6:** how many training posts were kept, the classifier's test accuracy, and a per-topic classification report.

## Screenshots

**LF summary**
![LF summary](screenshots/01_lf_summary.png)

**Label model vs. majority vote**
![Label model vs majority vote](screenshots/02_label_model_vs_majority.png)

**Classifier results**
![Classifier results](screenshots/03_classifier_results.png)

## Troubleshooting

- **`pip` can't find `snorkel==0.10.0`:** the environment isn't Python 3.11. Check with `python --version` and recreate it with `python=3.11`.
- **`ModuleNotFoundError` in the notebook:** select the **Python (snorkel)** kernel from the kernel picker.
- **Dataset download fails:** delete the `data/` folder and rerun the loading cell.
