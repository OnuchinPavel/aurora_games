# pip install wordfreq pymorphy3 pymorphy3-dicts-ru
from wordfreq import top_n_list, zipf_frequency
from pymorphy3 import MorphAnalyzer
from collections import defaultdict
import re

LANG = "ru"
TOP_N = 2500_000
MIN_LEN = 3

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

forms = top_n_list(LANG, TOP_N)
morph = MorphAnalyzer()
lemma_zipf = defaultdict(float)

for w in forms:
    w = w.lower()
    if len(w) < MIN_LEN:
        continue
    if not CYR_RE.match(w):
        continue

    p = morph.parse(w)[0]

    # Проверяем знание слова
    if hasattr(p, "is_known") and not p.is_known:
        continue

    # Проверяем разрешенные части речи
    if p.tag.POS not in ALLOWED_POS:
        continue

    # Проверяем запрещенные теги
    if any(tag in p.tag for tag in BANNED_TAGS):
        continue

    lemma = p.normal_form
    z = zipf_frequency(w, LANG)
    if z > lemma_zipf[lemma]:
        lemma_zipf[lemma] = z

# Сортируем по частоте (от большей к меньшей) и по алфавиту
filtered = sorted(lemma_zipf.items(), key=lambda x: (-x[1], x[0]))

# Сохраняем в файл только слова заглавными буквами
with open("data/russian_words.txt", "w", encoding="utf-8") as f:
    for lemma, zipf in filtered:
        f.write(lemma.upper() + "\n")

print(f"Слов сохранено: {len(filtered)}")
