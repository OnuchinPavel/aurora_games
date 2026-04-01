# find_subwords.py
# Python 3.8+ (совместим и с 3.13). Не требует pymorphy.
# Использует ваш CSV из предыдущего шага (ru_wordfreq_lemmas.csv).

import csv
import random
import argparse
from collections import defaultdict
import re
from typing import Dict, List, Tuple, Iterable, Set

CYRILLIC_RE = re.compile(r"^[а-яё]+$", re.IGNORECASE)


def load_words_from_csv(
    path: str, min_len: int = 2, only_cyrillic: bool = True
) -> List[str]:
    """
    Загружает слова из CSV. Ожидает колонку 'lemma' или 'word'.
    Фильтрует по длине и, при желании, по кириллице.
    """
    words: List[str] = []
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        # определим имя колонки со словом
        col = None
        for name in reader.fieldnames or []:
            if name.lower() in ("lemma", "word", "token"):
                col = name
                break
        if not col:
            raise ValueError("Не нашёл колонку со словами. Нужна 'lemma' или 'word'.")

        for row in reader:
            w = (row.get(col) or "").strip().lower()
            if not w:
                continue
            if only_cyrillic and not CYRILLIC_RE.match(w):
                continue
            if len(w) < min_len:
                continue
            words.append(w)

    # уберём дубликаты, если вдруг есть
    return sorted(set(words))


def signature(word: str) -> str:
    """Сигнатура слова — отсортированные буквы (учитывает повторы)."""
    return "".join(sorted(word))


def build_signature_index(
    words: Iterable[str], max_len: int = 5
) -> Dict[str, List[str]]:
    """
    Строит индекс сигнатур для слов длиной до max_len.
    Это ускоряет поиск анаграмм/подслов по сигнатуре.
    """
    index: Dict[str, List[str]] = defaultdict(list)
    for w in words:
        if len(w) <= max_len:  # для наших задач хватает <=5
            index[signature(w)].append(w)
    return index


def all_subsignatures_of(word: str, min_len: int = 2) -> Set[str]:
    """
    Все сигнатуры подслов слова, генерируя подмножества индексов (2^n вариантов).
    Например, 'трудо' -> {'дотру', 'дорт', 'дор', ...} в виде сигнатур (отсортированных).
    """
    n = len(word)
    letters = list(word)
    subsigs: Set[str] = set()
    # маски от 1 до (2^n - 1)
    for mask in range(1, 1 << n):
        # собираем подслово по маске
        sub = [letters[i] for i in range(n) if (mask >> i) & 1]
        if len(sub) < min_len:
            continue
        subsigs.add("".join(sorted(sub)))
    return subsigs


def pick_random_base_and_subwords(
    csv_path: str,
    base_len: int = 5,
    min_results: int = 4,
    max_results: int = 10,
    seed: int = None,
) -> Tuple[str, List[str]]:
    """
    Выбирает случайное 5-буквенное слово и находит 4–10 слов,
    которые составляются из его букв (включая более короткие).
    Возвращает (база, список_результатов).
    """
    if seed is not None:
        random.seed(seed)

    # 1) грузим слова и строим индекс
    words = load_words_from_csv(csv_path, min_len=2, only_cyrillic=True)
    words_by_len = [w for w in words if len(w) == base_len]
    if not words_by_len:
        raise ValueError(f"В словаре нет слов длины {base_len}")

    sig_index = build_signature_index(words, max_len=base_len)

    # 2) тасуем кандидатов-«баз» и ищем у кого достаточно подслов
    random.shuffle(words_by_len)

    for base in words_by_len:
        subsigs = all_subsignatures_of(base, min_len=2)

        # собираем все слова из индекса, соответствующие этим подсигнатурам
        candidates: Set[str] = set()
        for s in subsigs:
            for w in sig_index.get(s, []):
                candidates.add(w)

        # не обязательно исключать базовое слово, но можно:
        if base in candidates:
            candidates.remove(base)

        if len(candidates) >= min_results:
            # ограничим выбор до max_results, случайная подборка
            picked = sorted(
                random.sample(list(candidates), k=min(len(candidates), max_results))
            )
            return base, picked

    raise RuntimeError(
        f"Не удалось найти базовое слово длины {base_len} с >= {min_results} подсловами. "
        f"Попробуйте снизить min_results или расширить словарь."
    )


def main():
    ap = argparse.ArgumentParser(
        description="Поиск подслов из букв случайного 5-буквенного слова."
    )
    ap.add_argument(
        "--csv",
        required=True,
        help="Путь к CSV со словами (колонка 'lemma' или 'word').",
    )
    ap.add_argument(
        "--base-len", type=int, default=5, help="Длина базового слова (по умолчанию 5)."
    )
    ap.add_argument(
        "--min-results",
        type=int,
        default=4,
        help="Минимум найденных подслов (по умолчанию 4).",
    )
    ap.add_argument(
        "--max-results",
        type=int,
        default=10,
        help="Максимум выводимых подслов (по умолчанию 10).",
    )
    ap.add_argument(
        "--seed", type=int, default=None, help="Seed для воспроизводимости."
    )
    args = ap.parse_args()

    base, subs = pick_random_base_and_subwords(
        csv_path=args.csv,
        base_len=args.base_len,
        min_results=args.min_results,
        max_results=args.max_results,
        seed=args.seed,
    )

    # Вывод "в чат"
    print(f"Базовое слово ({args.base_len}): {base}")
    print(f"Подходящие подслова ({len(subs)} из {args.max_results} макс.):")
    for w in subs:
        print(" -", w)


if __name__ == "__main__":
    main()
