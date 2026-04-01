#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
wordwheel_level_crossword_ru.py
--------------------------------
Интерактивный генератор уровней для игры "круг букв → слова" + кроссворд.

Апдейты:
- Бэктрекинг-раскладка (корректные пересечения, без боковых касаний).
- Вариативность: температуры (anchor/words) и top-K выбор позиции.
- letters = уникальные буквы якоря (перемешаны).
- В консоль JSON не печатается (если не --print-json).
- Сохранение — по Y/N в new_levels2.
- ПЕЧАТАЕМ: все слова, выбранные в кроссворд, и ВСЕ слова из букв якоря (≥4).

Зависимости:
  pip install pymorphy3 wordfreq
"""

from __future__ import annotations
import argparse
import json
import random
import re
from collections import Counter, defaultdict
from pathlib import Path
from typing import Iterable, List, Tuple, Optional, Dict

# ====== Зависимости ======
try:
    from wordfreq import top_n_list, zipf_frequency
except Exception as e:
    raise SystemExit(
        "Не удалось импортировать wordfreq. Установите: pip install wordfreq"
    ) from e

try:
    from pymorphy3 import MorphAnalyzer
except Exception as e:
    raise SystemExit(
        "Не удалось импортировать pymorphy3. Установите: pip install pymorphy3"
    ) from e


# ====== Морфология/фильтры ======
CYR_RE = re.compile(r"^[а-яё]+$", re.IGNORECASE)
ALLOWED_POS = {"NOUN", "VERB", "INFN", "ADJF", "ADVB", "GRND", "PRTF", "PRTS", "COMP"}
BANNED_TAGS = {
    "Name",
    "Surn",
    "Patr",
    "Geox",
    "Orgn",
    "Abbr",
    "Init",
    "LATN",
    "PNCT",
    "NUMB",
    "ROMN",
}


def normalize(word: str) -> str:
    return word.lower().replace("ё", "е")


def upper_ru(ch: str) -> str:
    return "Ё" if ch == "ё" else ch.upper()


def is_cyrillic_word(w: str) -> bool:
    return bool(CYR_RE.fullmatch(w))


def is_good_by_morph(morph: MorphAnalyzer, w: str) -> bool:
    for p in morph.parse(w):
        tag_str = str(p.tag)
        if any(b in tag_str for b in BANNED_TAGS):
            continue
        if p.tag.POS in ALLOWED_POS:
            return True
    return False


def best_lemma(morph: MorphAnalyzer, w: str) -> str:
    parses = morph.parse(w)
    best = None
    best_score = -1.0
    for p in parses:
        tag_str = str(p.tag)
        if any(b in tag_str for b in BANNED_TAGS):
            continue
        if p.tag.POS in ALLOWED_POS and (p.score or 0) > best_score:
            best = p
            best_score = p.score or 0
    best = best or parses[0]
    return normalize(best.normal_form)


def build_lexicon(
    morph: MorphAnalyzer, top_n: int, min_zipf_lex: float, cand_len: Tuple[int, int]
) -> List[str]:
    raw = top_n_list("ru", n=top_n)
    lex: List[str] = []
    lo, hi = cand_len
    for w in raw:
        w = w.lower()
        if not is_cyrillic_word(w):
            continue
        if not (lo <= len(w) <= hi):
            continue
        if zipf_frequency(w, "ru") < min_zipf_lex:
            continue
        if not is_good_by_morph(morph, w):
            continue
        lex.append(w)
    # дедуп с сохранением порядка
    seen = set()
    out = []
    for w in lex:
        if w not in seen:
            seen.add(w)
            out.append(w)
    return out


def fits_letters(word: str, letters_counter: Counter) -> bool:
    cnt = Counter(normalize(word))
    return all(letters_counter[ch] >= k for ch, k in cnt.items())


# ====== мягкая выборка якоря ======
def pick_anchor(
    lexicon: List[str],
    min_zipf_anchor: float,
    anchor_len: Tuple[int, int],
    rng: random.Random,
    anchor_temp: float,
) -> str:
    lo, hi = anchor_len
    cands = [
        w
        for w in lexicon
        if lo <= len(w) <= hi and zipf_frequency(w, "ru") >= min_zipf_anchor
    ]
    if not cands:
        raise RuntimeError("Нет опорных слов по заданным условиям. Ослабьте пороги.")
    weights = [10 ** (anchor_temp * zipf_frequency(w, "ru")) for w in cands]
    s = sum(weights)
    r = rng.random() * s
    acc = 0.0
    for w, wt in zip(cands, weights):
        acc += wt
        if acc >= r:
            return w
    return cands[-1]


# ====== разнообразие ======
def hamming_dist_leq(a: str, b: str, thr: int) -> bool:
    if len(a) != len(b):
        return False
    mism = sum(1 for x, y in zip(a, b) if x != y)
    return mism <= thr


def edit_dist_leq1(a: str, b: str) -> bool:
    la, lb = len(a), len(b)
    if a == b:
        return True
    if abs(la - lb) > 1:
        return False
    if la == lb:
        return hamming_dist_leq(a, b, 1)
    if la > lb:
        a, b = b, a
        la, lb = lb, la
    i = j = diff = 0
    while i < la and j < lb:
        if a[i] == b[j]:
            i += 1
            j += 1
        else:
            diff += 1
            if diff > 1:
                return False
            j += 1
    return True


def is_near(a: str, b: str, mode: str, thr: int) -> bool:
    a, b = normalize(a), normalize(b)
    if mode == "off":
        return False
    if mode == "hamming":
        return hamming_dist_leq(a, b, thr)
    if mode == "edit":
        if thr <= 0:
            return a == b
        if thr == 1:
            return edit_dist_leq1(a, b)
        la, lb = len(a), len(b)
        if abs(la - lb) > thr:
            return False
        prev = list(range(lb + 1))
        for i in range(1, la + 1):
            cur = [i] + [0] * lb
            js, je = max(1, i - thr), min(lb, i + thr)
            for j in range(1, js):
                cur[j] = thr + 1
            for j in range(js, je + 1):
                cost = 0 if a[i - 1] == b[j - 1] else 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
            for j in range(je + 1, lb + 1):
                cur[j] = thr + 1
            prev = cur
        return prev[lb] <= thr
    raise ValueError(f"Неизвестный near-mode: {mode}")


def noisy_key(w: str, rng: random.Random, temp: float) -> tuple:
    z = zipf_frequency(w, "ru")
    jitter = temp * rng.random()
    return (-(z + jitter), w)


def select_diverse(
    words: List[str],
    near_mode: str,
    near_threshold: int,
    min_unique: int,
    rng: random.Random,
    temp: float,
) -> tuple[list[str], list[tuple[str, str]]]:
    ws = words[:]
    rng.shuffle(ws)
    ws = sorted(ws, key=lambda w: noisy_key(w, rng, temp))
    selected: List[str] = []
    removed: List[tuple[str, str]] = []
    for w in ws:
        conflict = next(
            (k for k in selected if is_near(w, k, near_mode, near_threshold)), None
        )
        if conflict:
            removed.append((w, conflict))
        else:
            selected.append(w)
    if len(selected) < min_unique:
        for w, _ in sorted(removed, key=lambda t: noisy_key(t[0], rng, temp)):
            if w not in selected:
                selected.append(w)
                if len(selected) >= min_unique:
                    break
    return sorted(selected, key=lambda w: (len(w), w)), removed


def select_diverse_stochastic(
    words: List[str],
    N: int,
    rng: random.Random,
    *,
    temp: float = 0.30,
    near_mode: str = "hamming",
    near_threshold: int = 1,
    anchor: Optional[str] = None,
    length_bonus: float = 2.5,  # НОВЫЙ параметр
) -> List[str]:
    zs = [zipf_frequency(w, "ru") for w in words]
    zmin = min(zs) if zs else 0.0
    alpha = max(0.35, 1.0 - temp)
    weights = []
    for w, z in zip(words, zs):
        base = (z - zmin + 0.1) ** alpha
        # Добавляем бонус за длину: слова из 5 букв в 1.5^2 = 2.25 раза вероятнее, чем из 3
        length_multiplier = length_bonus ** (len(w) - 3)
        jitter = 0.75 + 0.5 * rng.random()
        weights.append(base * length_multiplier * jitter)
    order_idx = _weighted_sample_no_replacement(words, weights, k=len(words), rng=rng)
    order = [words[i] for i in order_idx]

    selected: List[str] = []

    def _near(a, b):
        return is_near(a, b, near_mode, near_threshold)

    # anchor добавляем сразу
    if anchor and anchor in order:
        selected.append(anchor)

    for w in order:
        if len(selected) >= N:
            break
        if w == anchor and w in selected:
            continue
        if any(_near(w, s) for s in selected):
            continue
        selected.append(w)

    # если не добрали — просто докинем оставшимися по случайному порядку
    if len(selected) < N:
        for w in order:
            if len(selected) >= N:
                break
            if w not in selected:
                selected.append(w)

    # финальная сортировка — только для читаемости (НЕ обрезаем ещё раз!)
    return sorted(selected[:N], key=lambda w: (len(w), w))


def dedup_by_lemma(
    morph: MorphAnalyzer,
    words: List[str],
    rng: random.Random,
    force_keep: Optional[str] = None,
) -> List[str]:
    groups: Dict[str, List[str]] = defaultdict(list)
    for w in words:
        groups[best_lemma(morph, w)].append(w)
    for lst in groups.values():
        rng.shuffle(lst)
    picked = []
    for forms in groups.values():
        best = sorted(forms, key=lambda x: (-(zipf_frequency(x, "ru")), x))[0]
        picked.append(best)
    if force_keep and force_keep not in picked:
        lem = best_lemma(morph, force_keep)
        forms = groups.get(lem, [])
        if force_keep in forms:
            cur = sorted(forms, key=lambda x: (-(zipf_frequency(x, "ru")), x))[0]
            if cur in picked:
                picked[picked.index(cur)] = force_keep
            else:
                picked.append(force_keep)
        else:
            picked.append(force_keep)
    picked = list(dict.fromkeys(picked))
    return sorted(picked, key=lambda w: (len(w), w))


# ====== Кроссворд: строгая проверка и бэктрекинг ======
H, V = "H", "V"


def can_place(
    grid: Dict[Tuple[int, int], str], word_up: str, r0: int, c0: int, orient: str
) -> bool:
    """Запрещаем боковые касания, требуем пусто 'до' и 'после'. Каждое слово (кроме первого) должно пересекаться."""
    dr, dc = (0, 1) if orient == H else (1, 0)
    L = len(word_up)
    before = (r0 - dr, c0 - dc)
    after = (r0 + dr * L, c0 + dc * L)
    if grid.get(before, " ") != " ":
        return False
    if grid.get(after, " ") != " ":
        return False
    overlaps = 0
    for i, ch in enumerate(word_up):
        r, c = r0 + dr * i, c0 + dc * i
        cell = grid.get((r, c), " ")
        if cell != " " and cell != ch:
            return False
        if cell == " ":
            if orient == H:
                if grid.get((r - 1, c), " ") != " " or grid.get((r + 1, c), " ") != " ":
                    return False
            else:
                if grid.get((r, c - 1), " ") != " " or grid.get((r, c + 1), " ") != " ":
                    return False
        else:
            overlaps += 1
    if grid and overlaps == 0:
        return False
    return True


def place(
    grid: Dict[Tuple[int, int], str], word_up: str, r0: int, c0: int, orient: str
) -> list[Tuple[int, int]]:
    dr, dc = (0, 1) if orient == H else (1, 0)
    changed = []
    for i, ch in enumerate(word_up):
        r, c = r0 + dr * i, c0 + dc * i
        if grid.get((r, c), " ") == " ":
            grid[(r, c)] = ch
            changed.append((r, c))
    return changed


def undo(grid: Dict[Tuple[int, int], str], changed: list[Tuple[int, int]]):
    for rc in changed:
        if rc in grid:
            del grid[rc]


def bbox(grid: Dict[Tuple[int, int], str]) -> Tuple[int, int, int, int]:
    rs = [r for (r, _c) in grid]
    cs = [c for (_r, c) in grid]
    return min(rs), max(rs), min(cs), max(cs)


def possible_placements(
    grid: Dict[Tuple[int, int], str], word_up: str
) -> list[Tuple[int, int, str, int, int]]:
    """Возвращаем позиции (r0,c0,orient,overlaps,area_inc) с оценкой."""
    if not grid:
        return [(0, 0, H, 0, 0)]  # якорь
    letter_cells: Dict[str, list[Tuple[int, int]]] = defaultdict(list)
    for (r, c), ch in grid.items():
        letter_cells[ch].append((r, c))
    variants: list[Tuple[int, int, str, int, int]] = []
    for i, ch in enumerate(word_up):
        for r, c in letter_cells.get(ch, []):
            for orient in (H, V):
                dr, dc = (0, 1) if orient == H else (1, 0)
                r0, c0 = r - dr * i, c - dc * i
                if not can_place(grid, word_up, r0, c0, orient):
                    continue
                # оценка: пересечения + компактность
                if grid:
                    minr, maxr, minc, maxc = bbox(grid)
                    L = len(word_up)
                    nr_minr = min(minr, r0)
                    nr_maxr = max(maxr, r0 + (L - 1) * dr)
                    nr_minc = min(minc, c0)
                    nr_maxc = max(maxc, c0 + (L - 1) * dc)
                    old_area = (maxr - minr + 1) * (maxc - minc + 1)
                    new_area = (nr_maxr - nr_minr + 1) * (nr_maxc - nr_minc + 1)
                    area_inc = new_area - old_area
                else:
                    area_inc = 0
                overlaps = sum(
                    1
                    for j in range(len(word_up))
                    if grid.get((r0 + dr * j, c0 + dc * j), " ") == word_up[j]
                )
                variants.append((r0, c0, orient, overlaps, area_inc))
    return variants


def choose_variant(
    variants: list[Tuple[int, int, str, int, int]], rng: random.Random, topk: int
) -> list[Tuple[int, int, str, int, int]]:
    if not variants:
        return []
    variants.sort(
        key=lambda t: (-t[3], t[4])
    )  # больше пересечений, меньше рост площади
    k = max(1, min(topk, len(variants)))
    head = variants[:k]
    rng.shuffle(head)
    return head


def build_crossword_backtracking(
    words: list[str], rng: random.Random, placement_topk: int, temp: float
) -> Dict[Tuple[int, int], str]:
    """Собираем сетку с откатами."""
    words_sorted = sorted(words, key=lambda w: (-len(w), noisy_key(w, rng, temp)))
    grid: Dict[Tuple[int, int], str] = {}

    def dfs(idx: int) -> bool:
        if idx >= len(words_sorted):
            return True
        w = words_sorted[idx]
        w_up = "".join(upper_ru(ch) for ch in w)
        variants = possible_placements(grid, w_up)
        if not variants:
            return False
        for r0, c0, orient, _ov, _area in choose_variant(variants, rng, placement_topk):
            changed = place(grid, w_up, r0, c0, orient)
            if dfs(idx + 1):
                return True
            undo(grid, changed)
        return False

    base_up = "".join(upper_ru(ch) for ch in words_sorted[0])
    place(grid, base_up, 0, 0, H)
    if not dfs(1):
        raise RuntimeError(
            "Не удалось разложить кроссворд (даже с бэктрекингом). Попробуйте другие параметры."
        )
    return grid


def grid_to_matrix(grid: Dict[Tuple[int, int], str]) -> List[List[str]]:
    rows = [r for (r, _c) in grid.keys()]
    cols = [c for (_r, c) in grid.keys()]
    minr, maxr, minc, maxc = min(rows), max(rows), min(cols), max(cols)
    Ht, Wt = maxr - minr + 1, maxc - minc + 1
    mat = [[" " for _ in range(Wt)] for _ in range(Ht)]
    for (r, c), ch in grid.items():
        mat[r - minr][c - minc] = ch
    return mat


def print_pretty_matrix(mat: List[List[str]], empty: str = "_"):
    print("\n=== КРОССВОРД ===")
    for row in mat:
        print("".join(empty if ch == " " else ch for ch in row))


def summarize_by_length(words: Iterable[str]) -> dict[int, int]:
    d: Dict[int, int] = defaultdict(int)
    for w in words:
        d[len(w)] += 1
    return dict(sorted(d.items()))


def safe_filename_from_anchor(anchor: str) -> str:
    up = "".join(upper_ru(ch) for ch in anchor)
    cleaned = re.sub(r"\s+", "_", re.sub(r"[^0-9A-Za-zА-ЯЁа-яё _\-]", "_", up)).strip(
        "_"
    )
    return cleaned or "LEVEL"


def _weighted_sample_no_replacement(items, weights, k, rng):
    """
    Взвешенная выборка без возврата (Efraimidis–Spirakis).
    Возвращает список индексов выбранных элементов.
    """
    import math

    assert len(items) == len(weights)
    k = min(k, len(items))
    keys = []
    for i, w in enumerate(weights):
        w = max(float(w), 1e-9)  # веса > 0
        u = rng.random()
        # ключ: ln(u)/w — чем БОЛЬШЕ (менее отрицателен), тем вероятнее пройти отсев
        key = math.log(u) / w
        keys.append((key, i))
    keys.sort(reverse=True)  # топ по ключу
    return [i for (_key, i) in keys[:k]]


# ====== Один цикл генерации ======
def generate_level_once(
    morph: MorphAnalyzer,
    lexicon: List[str],
    rng: random.Random,
    N: int,
    min_zipf_anchor: float,
    anchor_len: Tuple[int, int],
    cand_len: Tuple[int, int],
    near_mode: str,
    near_threshold: int,
    temp: float,
    placement_topk: int,
    anchor_override: Optional[str],
    anchor_temp: float,
) -> dict:
    # 1) Якорь
    if anchor_override:
        anchor = normalize(anchor_override)
        if not is_cyrillic_word(anchor):
            raise RuntimeError("Параметр --anchor должен быть русским словом.")
        if not (anchor_len[0] <= len(anchor) <= anchor_len[1]):
            raise RuntimeError(
                "Длина --anchor вне разрешённого диапазона --anchor-len."
            )
    else:
        anchor = pick_anchor(
            lexicon,
            min_zipf_anchor=min_zipf_anchor,
            anchor_len=anchor_len,
            rng=rng,
            anchor_temp=anchor_temp,
        )

    letters_counter = Counter(normalize(anchor))
    # 2) Кандидаты из букв якоря (≤ длины якоря), все (без лемматизации), ≥4
    # max_len = min(cand_len[1], len(anchor))
    # all_words = [
    #     w
    #     for w in lexicon
    #     if 4 <= len(w) <= max_len and fits_letters(w, letters_counter)
    # ]
    # if not all_words:
    #     raise RuntimeError(
    #         "Не найдено слов из букв якоря. Ослабьте пороги/диапазоны или смените якорь."
    #     )
    # # гарантируем, что якорь в списке всех слов (если подходит по длине)
    # if len(anchor) >= 4 and anchor not in all_words:
    #     all_words.append(anchor)
    min_len = max(3, cand_len[0])  # минимум 3 по условию

    max_len = min(cand_len[1], len(anchor))

    all_words = [
        w
        for w in lexicon
        if min_len <= len(w) <= max_len and fits_letters(w, letters_counter)
    ]

    if len(anchor) >= min_len and anchor not in all_words:
        all_words.append(anchor)

    all_words = sorted(set(all_words), key=lambda w: (len(w), w))

    # 3) Дедуп по леммам и диверсификация для выбора кроссвордного набора
    # candidates = dedup_by_lemma(morph, all_words, rng, force_keep=anchor)
    # level_words, _ = select_diverse(
    #     candidates, near_mode, near_threshold, min_unique=max(N, 1), rng=rng, temp=temp
    # )

    candidates = dedup_by_lemma(morph, all_words, rng, force_keep=anchor)

    level_words = select_diverse_stochastic(
        candidates,
        N,
        rng,
        temp=temp,  # используем ваш же флаг --temp
        near_mode=near_mode,
        near_threshold=near_threshold,
        anchor=anchor,
    )

    # НИЧЕГО больше с level_words не делаем (не пересортировываем по Zipf и не обрезаем ещё раз),
    # чтобы не “съедать” случайность.

    # if anchor not in level_words:
    #     level_words = [anchor] + [w for w in level_words if w != anchor]
    # if len(level_words) > N:
    #     level_words = sorted(level_words, key=lambda w: noisy_key(w, rng, temp))[:N]
    #     level_words.sort(key=lambda w: (len(w), w))
    # elif len(level_words) < N:
    #     pool = [
    #         w
    #         for w in sorted(candidates, key=lambda w: noisy_key(w, rng, temp))
    #         if w not in level_words
    #     ]
    #     for w in pool:
    #         level_words.append(w)
    #         if len(level_words) >= N:
    #             break

    # 4) Кроссворд
    grid = build_crossword_backtracking(
        level_words, rng=rng, placement_topk=placement_topk, temp=temp
    )
    matrix = grid_to_matrix(grid)

    # 5) letters — уникальные буквы якоря (перемешаны)
    letters = list({upper_ru(ch) for ch in anchor})
    rng.shuffle(letters)

    return {
        "crossword": matrix,
        "letters": letters,
        "words": level_words,
        "anchor": anchor,
        "all_words": all_words,
    }


# ====== CLI (интерактивный цикл) ======
def main():
    ap = argparse.ArgumentParser(
        description="Интерактивный генератор уровня и кроссворда (ru). Ctrl+C — выход."
    )
    ap.add_argument(
        "--n", type=int, default=6, help="Сколько слов выбрать для уровня (N)."
    )
    ap.add_argument(
        "--top-n",
        type=int,
        default=1000000,
        help="Сколько верхних токенов взять из wordfreq.",
    )
    ap.add_argument(
        "--min-zipf-lex",
        type=float,
        default=3.0,
        help="Мин. Zipf для лексикона-кандидатов.",
    )
    ap.add_argument(
        "--min-zipf-anchor",
        type=float,
        default=3.5,
        help="Мин. Zipf для опорного слова.",
    )
    ap.add_argument(
        "--anchor-len",
        type=int,
        nargs=2,
        default=(4, 10),
        metavar=("MIN", "MAX"),
        help="Длина якоря.",
    )
    # ВАЖНО: минимум 4, т.к. «длина > 3»
    ap.add_argument(
        "--cand-len",
        type=int,
        nargs=2,
        default=(3, 8),
        metavar=("MIN", "MAX"),
        help="Длина слов-кандидатов (минимум 4 по условию задачи).",
    )
    ap.add_argument(
        "--near-mode",
        choices=["off", "hamming", "edit"],
        default="hamming",
        help="Метрика похожести.",
    )
    ap.add_argument(
        "--near-threshold",
        type=int,
        default=1,
        help="Порог похожести (1 = отличается на 1 букву).",
    )
    ap.add_argument(
        "--temp",
        type=float,
        default=0.20,
        help="Случайность при выборе слов (0..~0.5).",
    )
    ap.add_argument(
        "--anchor-temp",
        type=float,
        default=0.50,
        help="Случайность при выборе якоря (0..1).",
    )
    ap.add_argument(
        "--placement-topk",
        type=int,
        default=3,
        help="top-K позиций для случайного выбора (>=1).",
    )
    ap.add_argument(
        "--seed",
        type=int,
        default=None,
        help="Сид (оставь пустым для настоящего рандома).",
    )
    ap.add_argument(
        "--save-dir", type=str, default="new_levels2", help="Папка для сохранения JSON."
    )
    ap.add_argument("--yes", action="store_true", help="Сохранять без подтверждения.")
    ap.add_argument(
        "--no", action="store_true", help="Никогда не сохранять (только просмотр)."
    )
    ap.add_argument(
        "--show",
        type=int,
        default=0,
        help="Показать первые K слов уровня (диагностика).",
    )
    ap.add_argument(
        "--anchor",
        type=str,
        default=None,
        help="Зафиксировать опорное слово (например: --anchor фирма).",
    )
    ap.add_argument(
        "--print-json",
        action="store_true",
        help="Печатать JSON в консоль (по умолчанию — нет).",
    )

    args = ap.parse_args()
    N = max(1, args.n)
    rng = random.Random(args.seed)

    morph = MorphAnalyzer()
    lexicon = build_lexicon(
        morph,
        top_n=args.top_n,
        min_zipf_lex=args.min_zipf_lex,
        cand_len=tuple(args.cand_len),
    )

    save_dir = Path(args.save_dir)
    save_dir.mkdir(parents=True, exist_ok=True)

    print(
        "Интерактивный режим. Ответы Y/N про сохранение. Следующий уровень — после ответа. Выход — Ctrl+C."
    )
    try:
        while True:
            level = generate_level_once(
                morph=morph,
                lexicon=lexicon,
                rng=rng,
                N=N,
                min_zipf_anchor=args.min_zipf_anchor,
                anchor_len=tuple(args.anchor_len),
                cand_len=tuple(args.cand_len),
                near_mode=args.near_mode,
                near_threshold=args.near_threshold,
                temp=args.temp,
                placement_topk=args.placement_topk,
                anchor_override=args.anchor,
                anchor_temp=args.anchor_temp,
            )

            # ========== Человекочитаемый вывод ==========
            print_pretty_matrix(level["crossword"], empty="_")
            print("\nБуквы:", " ".join(level["letters"]))
            print("Якорь :", level["anchor"].upper())

            # СЛОВА В КРОССВОРДЕ (выбранные)
            used = level["words"]
            print(f"\nСлова в кроссворде ({len(used)}):")
            print(", ".join(w.upper() for w in used))

            # ВСЕ СЛОВА ИЗ БУКВ (>=4)
            all_words = level["all_words"]
            print(f"\nВсе слова из этих букв (≥4, {len(all_words)}):")
            # группируем по длине для удобства
            by_len: Dict[int, List[str]] = defaultdict(list)
            for w in all_words:
                by_len[len(w)].append(w)
            for L in sorted(by_len):
                row = ", ".join(sorted(by_len[L]))
                print(f"{L}-букв.: {row}")

            # JSON-предпросмотр (опционально)
            if args.print_json:
                payload_preview = {
                    "crossword": level["crossword"],
                    "letters": level["letters"],
                    "anchor": level["anchor"],
                    "words": level["words"],
                    "all_words": level["all_words"],
                }
                print("\n=== JSON (preview) ===")
                print(json.dumps(payload_preview, ensure_ascii=False, indent=2))

            # ========== Сохранение ==========
            payload = {"crossword": level["crossword"], "letters": level["letters"]}
            fname = safe_filename_from_anchor(level["anchor"]) + ".json"
            fpath = save_dir / fname

            def do_save():
                with open(fpath, "w", encoding="utf-8") as f:
                    json.dump(payload, f, ensure_ascii=False, indent=2)
                print(f"💾 Сохранено: {fpath}")

            if args.yes and not args.no:
                do_save()
            elif args.no and not args.yes:
                print("⏭️  Сохранение пропущено (--no).")
            else:
                while True:
                    try:
                        ans = (
                            input(
                                f"\nСохранить уровень в '{fpath}'? [Y/N] (Ctrl+C — выход): "
                            )
                            .strip()
                            .lower()
                        )
                    except EOFError:
                        ans = "n"
                    if ans in {"y", "yes", "д", "да"}:
                        if fpath.exists():
                            try:
                                ow = (
                                    input(
                                        f"Файл '{fpath.name}' уже существует. Перезаписать? [Y/N]: "
                                    )
                                    .strip()
                                    .lower()
                                )
                            except EOFError:
                                ow = "n"
                            if ow not in {"y", "yes", "д", "да"}:
                                print("❎ Перезапись отменена.")
                                break
                        do_save()
                        break
                    elif ans in {"n", "no", "н", "нет"}:
                        print("❎ Не сохраняем.")
                        break
                    else:
                        print("Пожалуйста, ответьте 'Y'/'N' (или 'Да'/'Нет').")

            try:
                input("\nНажмите Enter для следующего уровня (Ctrl+C — выход)... ")
            except EOFError:
                pass

    except KeyboardInterrupt:
        print("\n👋 Выход. До встречи!")


if __name__ == "__main__":
    main()
