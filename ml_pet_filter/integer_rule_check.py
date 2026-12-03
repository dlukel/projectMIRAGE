"""
integer_rule_check.py
Turns Model B (StandardScaler + LogisticRegression) into the whole-number rule used in
pet_decision.vhd, and checks that the two always agree.

Run it from the dataset folder (the one with classes/ and annotations/):
    python integer_rule_check.py
"""
from pathlib import Path
import numpy as np
import pandas as pd
from sklearn.preprocessing import StandardScaler
from sklearn.linear_model import LogisticRegression

N = 125  # samples per recording

# --- features, same as the notebook, plus 125*energy as a whole number ---
rows = []
for folder, label in [(Path("classes/class_0_Human"), 1), (Path("classes/class_2_Dog"), 0)]:
    for f in folder.glob("*.csv"):
        x = pd.read_csv(f)["value"].to_numpy().astype(np.int64)
        rows.append({
            "file": f"{folder.name}/{f.name}",
            "is_human": label,
            "p2p": int(x.max() - x.min()),
            "energy": float(((x - x.mean()) ** 2).sum()),
            "energy_x125": int(N * (x ** 2).sum() - x.sum() ** 2),  # = 125*energy, no division
        })
features = pd.DataFrame(rows)

def split(name):
    files = Path(f"annotations/instances_{name}_list.txt").read_text().split()
    return features[features["file"].isin(files)]

train, test = split("train"), split("test")

# --- Model B, exactly as in the notebook ---
X_cols = ["p2p", "energy"]
scaler = StandardScaler()
model_b = LogisticRegression().fit(scaler.fit_transform(train[X_cols]), train["is_human"])

# --- fold the scaler into the weights: human if a*p2p + e*energy + c >= 0 ---
w1, w2 = model_b.coef_[0]
b = model_b.intercept_[0]
m1, m2 = scaler.mean_
s1, s2 = scaler.scale_
a = w1 / s1
e = w2 / s2
c = b - w1 * m1 / s1 - w2 * m2 / s2
print(f"one-line rule: human if {a:.5f}*p2p {e:+.3e}*energy {c:+.4f} >= 0")

# --- divide by -e/125 so energy_x125 has weight -1, then round ---
unit = -e / N
A = round(a / unit)
C = round(c / unit)
print(f"integer rule:  human if {A}*p2p - energy_x125 {C:+d} >= 0")

# --- check: integer rule vs Model B ---
for name, df in [("test", test), ("all 2000", features)]:
    model_pred = model_b.predict(scaler.transform(df[X_cols]))
    int_pred = (A * df["p2p"] - df["energy_x125"] + C >= 0).astype(int).to_numpy()
    agree = (model_pred == int_pred).sum()
    print(f"{name}: integer rule agrees with Model B on {agree}/{len(df)}, "
          f"accuracy {np.mean(int_pred == df['is_human']):.1%}")
