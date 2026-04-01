Инструкции по настройке сцен Solitaire
1. Подготовка ресурсов
Скопируй папки из freecell/:

cp -r freecell/card_info solitaire/
cp -r freecell/assets solitaire/
2. Создание сцены PlayingCard (playing_card.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card/playing_card.gd
Добавь структуру узлов:

SolitairePlayingCard (Control) ← скрипт playing_card.gd
├── FrontFace (Control)
│   └── TextureRect
└── BackFace (Control)
    └── TextureRect
Настройка TextureRect:
FrontFace/TextureRect: размер 140×190 (или твой размер карты)
BackFace/TextureRect: такой же размер, установи текстуру рубашки карты
Сохрани как: solitaire/scenes/card/playing_card.tscn
3. Создание сцены CardFactory (solitaire_card_factory.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card_factory/solitaire_card_factory.gd
В Inspector настрой:
Card Scene: выбери playing_card.tscn
Card Asset Dir: res://solitaire/assets/images/cards
Card Info Dir: res://solitaire/card_info
Back Image: выбери текстуру рубашки
Сохрани как: solitaire/scenes/card_factory/solitaire_card_factory.tscn
4. Создание сцены Foundation (foundation.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card_container/foundation.gd
Добавь дочерние узлы:

SolitaireFoundation (Control) ← скрипт foundation.gd
├── Sensor (TextureRect) ← изображение пустого места под карту
└── DropZone (DropZone) ← из addons/card-framework
Настройка в Inspector:
Suit: выбери масть (HEART, SPADE, DIAMOND, CLUB)
Max Stack Display: 13
Stack Display Gap: 0 (карты лежат стопкой)
Card Face Up: true
Layout: DOWN
Enable Drop Zone: true
Сохрани как: solitaire/scenes/card_container/foundation.tscn
5. Создание сцены Tableau (tableau.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card_container/tableau.gd
Добавь дочерние узлы (как у Foundation)
Настройка в Inspector:
Max Stack Display: 52
Stack Display Gap: 35 (расстояние между картами)
Max Stack Length: 400 (максимальная высота стопки в пикселях)
Card Face Up: true
Layout: DOWN
Restrict To Top Card: false (важно!)
Enable Drop Zone: true
Align Drop Zone With Top Card: true
Сохрани как: solitaire/scenes/card_container/tableau.tscn
6. Создание сцены Stock (stock.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card_container/stock.gd
Добавь Sensor (TextureRect) для отображения пустой колоды
Настройка в Inspector:
Draw Count: 1 (для лёгкого режима) или 3 (для классического)
Max Stack Display: 1
Stack Display Gap: 0
Card Face Up: false
Allow Card Movement: false
Enable Drop Zone: false
Важно: Подключи сигнал gui_input к методу _on_gui_input
Сохрани как: solitaire/scenes/card_container/stock.tscn
7. Создание сцены Waste (waste.tscn)
Создай новую сцену → Корневой узел: Control
Присвой скрипт: solitaire/scenes/card_container/waste.gd
Добавь Sensor и DropZone
Настройка в Inspector:
Visible Spread: 3 (сколько карт показывать веером)
Spread Gap: 30 (расстояние между картами веера)
Max Stack Display: 52
Card Face Up: true
Layout: RIGHT
Restrict To Top Card: true
Enable Drop Zone: false (нельзя класть карты в waste)
Сохрани как: solitaire/scenes/card_container/waste.tscn
8. Создание главной сцены (solitaire_game.tscn)
Создай новую сцену → Корневой узел: Node
Присвой скрипт: solitaire/scenes/main_game/solitaire_game.gd
Структура сцены:

SolitaireGame (Node) ← скрипт solitaire_game.gd
├── TimeLiteral (RichTextLabel) ← текст "Time"
├── Time (Button) ← отображение времени
├── ScoreLiteral (RichTextLabel) ← текст "Score"  
├── Score (Button) ← отображение очков
├── ButtonRestartGame (Button)
├── ButtonUndo (Button)
├── ButtonMenu (Button)
├── CardManager (CardManager из addons)
│   ├── Stock (инстанс stock.tscn)
│   ├── Waste (инстанс waste.tscn)
│   ├── Foundation_Heart (инстанс foundation.tscn, suit=HEART)
│   ├── Foundation_Spade (инстанс foundation.tscn, suit=SPADE)
│   ├── Foundation_Diamond (инстанс foundation.tscn, suit=DIAMOND)
│   ├── Foundation_Club (инстанс foundation.tscn, suit=CLUB)
│   ├── Tableau_1 (инстанс tableau.tscn)
│   ├── Tableau_2 (инстанс tableau.tscn)
│   ├── Tableau_3 (инстанс tableau.tscn)
│   ├── Tableau_4 (инстанс tableau.tscn)
│   ├── Tableau_5 (инстанс tableau.tscn)
│   ├── Tableau_6 (инстанс tableau.tscn)
│   ├── Tableau_7 (инстанс tableau.tscn)
│   └── SolitaireCardFactory (инстанс solitaire_card_factory.tscn)
├── GameGenerator (Node) ← скрипт game_generator.gd
├── RestartGameDialog (ConfirmationDialog)
├── GoToMenuDialog (ConfirmationDialog)
├── Information (TextEdit) ← для отладки
└── ResultDialog (AcceptDialog)
    └── BodyText (RichTextLabel)
9. Расположение элементов (примерные координаты)

┌─────────────────────────────────────────────────────┐
│  [Stock]  [Waste]     [F♥] [F♠] [F♦] [F♣]          │
│   (20,20) (180,20)    (420,20)(560,20)(700,20)(840,20)
│                                                     │
│  [T1]  [T2]  [T3]  [T4]  [T5]  [T6]  [T7]          │
│  (20,  (160, (300, (440, (580, (720, (860,         │
│   230)  230)  230)  230)  230)  230)  230)         │
│                                                     │
│        [Restart] [Undo] [Menu]   Time: 0  Score: 0 │
└─────────────────────────────────────────────────────┘
Размер карты: 140×190 пикселей (стандартный)
10. Настройка CardManager
В Inspector для CardManager:
Card Size: Vector2(140, 190)
Card Factory Scene: выбери solitaire_card_factory.tscn
Debug Mode: false (включи для отладки drop zones)
11. Запуск игры
В _ready() главной сцены можно добавить автозапуск:

func _ready() -> void:
    # ... существующий код ...
    
    # Автоматически начать новую игру
    game_seed = Time.get_unix_time_from_system()
    call_deferred("new_game")
Или добавь кнопку "New Game" в UI.
Различия режимов сложности
Параметр	Easy	Classic
draw_count	1	3
visible_spread (Waste)	1	3
Update Todos

Create PlayingCard class for Solitaire with face-down support

Create Foundation container (same as FreeCell)

Create Tableau container with face-down card support

Create Stock container (deck)

Create Waste container (drawn cards)

Create GameGenerator for Solitaire dealing

Create main SolitaireGame orchestrator

Create CardFactory for Solitaire

Write scene setup instructions
Готово!
Созданные файлы:
Файл	Описание
playing_card.gd	Карта с мастью, номером и цветом
foundation.gd	Фундамент (A→K по масти)
tableau.gd	Столбец с закрытыми/открытыми картами
stock.gd	Колода (клик = взять карты)
waste.gd	Сброс (открытые карты из колоды)
game_generator.gd	Генератор раздачи
solitaire_game.gd	Главный оркестратор игры
solitaire_card_factory.gd	Фабрика карт
Ключевые особенности реализации:
Закрытые карты - в Tableau нижние карты закрыты, открываются при удалении верхней
Stock + Waste - клик по колоде перемещает карты в сброс, пустая колода перезаряжается из сброса
Только King на пустой Tableau - в отличие от FreeCell
Auto-move - тузы и следующие карты автоматически уходят в фундамент
Подсчёт очков - +10 за карту в фундаменте, +5 за открытие карты, -20 за перезарядку колоды
Следующие шаги:
Скопируй ресурсы (card_info/, assets/)
Создай .tscn сцены по инструкциям выше
Расположи элементы на главной сцене
Запусти и проверь!