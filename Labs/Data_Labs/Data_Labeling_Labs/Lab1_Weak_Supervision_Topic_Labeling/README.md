# Weakly Supervised Topic Labeling with Snorkel

The purpose of this lab is to practice programmatic data labeling with Snorkel.

The lab labels newsgroup posts into four topics (medicine, space, autos, computer graphics) without hand-labeling the training data. Labeling functions (LFs) vote on each post, Snorkel's `LabelModel` combines the votes, and a text classifier is trained on the resulting labels.

## Key concepts

**Weak supervision.** Hand-labeling thousands of examples is slow and expensive. Weak supervision replaces hand labels with simple, imperfect rules. Each rule is noisy on its own, but combining many of them produces labels good enough to train a model.

**Labeling functions (LFs).** An LF is a small Python function that looks at one example and either returns a label or **abstains** (`-1`) when it has no opinion. For example, an LF might label a post MED if it contains the word "doctor". LFs can use keywords, regex patterns, or other signals such as sentiment from TextBlob.

**Preprocessors.** A preprocessor prepares an example before an LF sees it. In this lab, one splits each post into lowercase words so keyword LFs match whole words only, and another adds a sentiment score.

**LF metrics.** `LFAnalysis` measures each LF on a small labeled dev set:
- **Coverage:** the share of examples the LF labels.
- **Overlaps:** the share it labels that another LF also labels.
- **Conflicts:** the share where another LF gives a different label.
- **Empirical accuracy:** how often its labels are correct.

A good LF is accurate. High coverage is a bonus.

**Combining LFs.** Each example can receive several votes, or none. **Majority vote** picks the most common label and treats every LF equally. Snorkel's **LabelModel** learns how reliable each LF is from where the LFs agree and disagree, without using any true labels, and weights their votes accordingly. The LabelModel helps most when LFs overlap and conflict often. When they rarely overlap, the two methods give similar results.

**Training a classifier on weak labels.** The LFs only label examples that match their rules. A classifier trained on those weak labels learns from all the words in each post, so it can also label examples that no LF covered. That is why the classifier usually scores higher than the LFs themselves.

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