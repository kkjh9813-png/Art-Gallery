"""측정 기록(ROW 줄)으로 전시물 구분 숫자를 배웁니다.

  python3 train.py 기록1.log 기록2.log ... -o ../../ios/ArtGallery/Resources/ExhibitModel.json
  python3 train.py 배울기록.log --test 새기록.log    # 배우지 않은 사진으로 채점만
"""
import argparse, base64, json, re
import numpy as np


def read(paths):
    kinds, truth, vectors = [], [], []
    for path in paths:
        for line in open(path, encoding="utf-8", errors="ignore"):
            m = re.search(r" ROW (\S+) (\d) \S+ \S+ \S+ \d+ \[.*?\] (\S+)", line)
            if m:
                kinds.append(m[1]); truth.append(int(m[2]))
                vectors.append(np.frombuffer(base64.b64decode(m[3]), dtype=np.int8) / 500)
    return np.array(kinds), np.array(truth), np.array(vectors, float)


def fit(x, y, care, l2=3e-4, rounds=600):
    """전시물과 일상 사진의 비중을 같게 둔 로지스틱 회귀. care는 사진마다의 비중입니다."""
    mean = x.mean(0); x = x - mean
    weight = np.where(y == 1, .5 * care / care[y == 1].sum(), .5 * care / care[y == 0].sum())
    step = 4 / (np.linalg.norm(x * np.sqrt(weight)[:, None], 2) ** 2 + 4 * l2)
    w = np.zeros(x.shape[1]); b = 0.; vw, vb = w, b
    for t in range(rounds):
        gap = weight * (1 / (1 + np.exp(-(x @ vw + vb))) - y)
        nw, nb = vw - step * (x.T @ gap + l2 * vw), vb - gap.sum()
        k = t / (t + 3)
        vw, vb, w, b = nw + k * (nw - w), nb + k * (nb - b), nw, nb
    return w, b - w @ mean


def held_out(x, y, care):
    """다섯 묶음으로 나눠, 배우지 않은 사진의 점수만 모읍니다."""
    part = np.random.RandomState(1).permutation(len(y)) % 5
    score = np.zeros(len(y))
    for k in range(5):
        w, b = fit(x[part != k], y[part != k], care[part != k]); score[part == k] = x[part == k] @ w + b
    return score


def report(name, kinds, y, score, limit):
    print(f"{name}: 전시물을 찾음 {np.mean(score[y == 1] >= limit):.1%}, 일상 사진을 착각 {np.mean(score[y == 0] >= limit):.1%} (기준 {limit:.3f})")
    print("  " + "  ".join(f"{k}{'*' if y[kinds == k][0] else ''} {np.mean(score[kinds == k] >= limit):.0%}" for k in sorted(set(kinds))))


a = argparse.ArgumentParser(); a.add_argument("logs", nargs="+"); a.add_argument("--test", nargs="*"); a.add_argument("-o")
a = a.parse_args()
kinds, y, x = read(a.logs)
posing = kinds == "posing"
care = np.where(posing, 4., 1.)  # 작품 앞에 선 사람 사진은 헷갈리기 쉬워 더 비중 있게 배웁니다.
score = held_out(x, y, care)
# 미술관 밖에서는 일상 사진을 2%만, 미술관에서는 5%까지 착각하는 선
limit, museum = (float(np.quantile(score[(y == 0) & ~posing], q)) for q in (.98, .95))
print(f"사진 {len(y)}장, 전시물 {y.sum()}장 (* 표시가 전시물)")
report("미술관 밖", kinds, y, score, limit); report("미술관 안", kinds, y, score, museum)
w, b = fit(x, y, care)
if a.test:
    k2, y2, x2 = read(a.test); s2 = x2 @ w + b
    report("새 사진, 밖", k2, y2, s2, limit); report("새 사진, 안", k2, y2, s2, museum)
if a.o:
    json.dump({"weights": [round(float(v), 4) for v in w], "bias": round(float(b), 4), "limit": round(limit, 3), "museumLimit": round(museum, 3)}, open(a.o, "w"))
