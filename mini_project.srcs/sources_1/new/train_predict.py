import re
import pandas as pd
import numpy as np
from sklearn.model_selection import LeaveOneOut
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import mean_absolute_error, r2_score
import matplotlib.pyplot as plt

# Set to True to also give the model the picture size (height, width) as inputs.
# Power and utilization depend on the size of the implemented design, so with False
# the model only sees picture content and its power predictions stay close to the average.
USE_SIZE_FEATURES = False

df = pd.read_csv("hw_dataset.csv")
feature_cols = ["mean_intensity", "std_intensity", "edge_density", "mean_gradient", "entropy"]
if USE_SIZE_FEATURES:
    feature_cols += [c for c in ("height", "width") if c in df.columns]
X = df[feature_cols]

targets = ["power_W", "dynamic_W", "static_W", "signals_W", "logic_W", "cycles"]

# ---------------------------------------------------------------------
# Summary table (cycles, power_W, dynamic_W, static_W, signals_W, logic_W)
# ---------------------------------------------------------------------
table_cols = ["cycles", "power_W", "dynamic_W", "static_W", "signals_W", "logic_W"]
row = df.iloc[0]
col_width = 12
print("\n===== Parameter summary table =====\n")
print("".join(f"{c:<{col_width}}" for c in table_cols))
print("-" * (col_width * len(table_cols)))
print("".join(f"{row[c]:<{col_width}.3f}" for c in table_cols))
print()


def zoom_limits(values, min_pad):
    """Axis limits that fit the data tightly, so small differences are visible."""
    lo, hi = float(np.min(values)), float(np.max(values))
    span = hi - lo
    pad = span * 0.15 if span > 0 else max(abs(hi) * 0.05, min_pad)
    return lo - pad, hi + pad


def make_plot(target, images, actuals, preds):
    # power values are tiny in watts, so draw them in milliwatts
    is_power = target.endswith("_W")
    scale = 1000.0 if is_power else 1.0
    unit = "mW" if is_power else ""
    a = np.array(actuals, dtype=float) * scale
    p = np.array(preds, dtype=float) * scale
    err = p - a
    nums = [int(re.findall(r"\d+", str(i))[0]) for i in images]
    order = np.argsort(nums)
    x = np.array(nums)[order]
    min_pad = 0.5 if is_power else 1.0
    lo, hi = zoom_limits(np.concatenate([a, p]), min_pad)

    fig, ax = plt.subplots(1, 3, figsize=(17, 5), dpi=110)

    # 1) actual vs predicted, axes zoomed to the data
    ax[0].scatter(a, p, s=28)
    ax[0].plot([lo, hi], [lo, hi], "r--", label="perfect prediction")
    ax[0].set_xlim(lo, hi)
    ax[0].set_ylim(lo, hi)
    ax[0].set_xlabel(f"Actual {unit}".strip())
    ax[0].set_ylabel(f"Predicted {unit}".strip())
    ax[0].set_title("Actual vs predicted (zoomed)")
    ax[0].legend()
    ax[0].grid(alpha=0.3)

    # 2) image by image
    ax[1].plot(x, a[order], "o-", label="Actual", markersize=4)
    ax[1].plot(x, p[order], "s--", label="Predicted", markersize=4)
    ax[1].set_ylim(lo, hi)
    ax[1].set_xlabel("Image number")
    ax[1].set_ylabel(f"{target} {unit}".strip())
    ax[1].set_title("Image by image")
    ax[1].legend()
    ax[1].grid(alpha=0.3)

    # 3) error of every image
    ax[2].bar(x, err[order], width=0.8, color=np.where(err[order] >= 0, "tab:orange", "tab:blue"))
    ax[2].axhline(0, color="black", linewidth=0.8)
    e = max(float(np.max(np.abs(err))), 1e-9)
    ax[2].set_ylim(-e * 1.3, e * 1.3)
    ax[2].set_xlabel("Image number")
    ax[2].set_ylabel(f"Predicted - actual {unit}".strip())
    ax[2].set_title("Error per image")
    ax[2].grid(alpha=0.3)

    fig.suptitle(f"{target}: leave-one-out prediction" + (" (in milliwatts)" if is_power else ""))
    fig.tight_layout()
    fig.savefig(f"{target}_prediction.jpg")
    plt.close(fig)


for target in targets:
    y = df[target]
    constant = y.nunique() == 1

    model = RandomForestRegressor(n_estimators=100, random_state=42)
    preds, actuals = [], []
    for tr, te in LeaveOneOut().split(X):
        model.fit(X.iloc[tr], y.iloc[tr])
        preds.append(model.predict(X.iloc[te])[0])
        actuals.append(y.iloc[te].values[0])

    mae = mean_absolute_error(actuals, preds)
    if constant:
        # R2 is undefined when the actual values never change
        print(f"\n[{target}] Leave-One-Out MAE={mae:.4f}  "
              f"R2=undefined (constant across all images)")
    else:
        r2 = r2_score(actuals, preds)
        print(f"\n[{target}] Leave-One-Out MAE={mae:.4f}  R2={r2:.3f}")

    for img, a_, p_ in zip(df["image"], actuals, preds):
        print(f"  {img:12s} actual={a_:.4f}  predicted={p_:.4f}")

    model.fit(X, y)
    importances = pd.Series(model.feature_importances_, index=feature_cols)
    print("  Feature importances:\n", importances.sort_values(ascending=False))

    make_plot(target, df["image"], actuals, preds)
    print(f"  Saved {target}_prediction.jpg")
