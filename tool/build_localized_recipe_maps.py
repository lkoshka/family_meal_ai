#!/usr/bin/env python3
"""Build flat offline translation maps for bundled recipe content."""

from __future__ import annotations

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "assets/data/recipe_catalog.json"
SEEDER = ROOT / "lib/services/recipe_seeder.dart"
OUTPUT = ROOT / "assets/i18n"


NAMES_EN = [
    "Spinach and cheddar omelet",
    "Fried eggs with mushrooms and tomatoes",
    "Cottage cheese with apple and almonds",
    "Yogurt with banana and oats",
    "Cottage cheese and herb omelet",
    "Oat and banana pancakes",
    "Shakshuka with sweet pepper",
    "Cottage cheese with cucumber and egg",
    "Chicken breast with broccoli and garlic",
    "Chicken with mushrooms in yogurt sauce",
    "Chicken with eggplant and tomatoes",
    "Chicken with chickpeas in tomato sauce",
    "Chicken with brown rice and sweet pepper",
    "Chicken and zucchini patties",
    "Turkey with mushrooms and spinach",
    "Turkey with lentils",
    "Turkey with zucchini and sweet pepper",
    "Turkey meatballs with tomatoes",
    "Oven-baked salmon with zucchini",
    "Salmon with spinach and yogurt",
    "Salmon with brown rice and broccoli",
    "White fish with tomatoes and olive oil",
    "White fish with broccoli mash",
    "Tuna with beans and tomatoes",
    "Shrimp with garlic and zucchini",
    "Shrimp with brown rice and sweet pepper",
    "Beef with mushrooms and onion",
    "Beef with cabbage and tomatoes",
    "Beef with rice and sweet pepper",
    "Beef with lentils and carrots",
    "Beef with eggplant and garlic",
    "Beef with buckwheat and mushrooms",
    "Chickpea, cucumber, and tomato salad",
    "Avocado and egg salad",
    "Chicken and avocado salad",
    "Tuna and egg salad",
    "Shrimp and avocado salad",
    "Cottage cheese and tomato salad",
    "Tofu with broccoli and mushrooms",
    "Tofu with eggplant and tomatoes",
    "Chickpeas with zucchini and sweet pepper",
    "Lentils with tomatoes and spinach",
    "Black beans with rice",
    "Baked eggplant with chickpeas",
    "Buckwheat with mushrooms and onion",
    "Couscous with chickpeas and vegetables",
    "Pasta with broccoli and parmesan",
    "Pasta with tuna and tomatoes",
    "Vegetable lentil soup",
    "Chicken and rice soup",
    "Tomato soup with black beans",
    "Vegetable soup with turkey",
    "Mushroom soup with buckwheat",
    "Zucchini and tomato omelet",
    "Mushroom and avocado omelet",
    "Fried eggs with spinach and sweet pepper",
    "Shakshuka with zucchini",
    "Broccoli and cheddar omelet",
    "Fried eggs with avocado and tomatoes",
    "Shakshuka with mushrooms",
    "Turkey and spinach omelet",
    "Tuna and cucumber salad",
    "Egg, cucumber, and tomato salad",
    "Turkey and cucumber salad",
    "Salmon and avocado salad",
    "Beef and sweet pepper salad",
    "Turkey and egg salad",
    "Salmon and egg salad",
    "Avocado, tomato, and cucumber salad",
    "Turkey in sour cream mushroom sauce",
    "Turkey with avocado and spinach",
    "Turkey with zucchini and cheddar",
    "Turkey with tomatoes and mushrooms",
    "Beef with zucchini and sweet pepper",
    "Beef with spinach and cheddar",
    "Beef in sour cream mushroom sauce",
    "Beef with avocado and tomatoes",
    "Salmon with spinach and avocado",
    "Salmon with mushrooms and cheddar",
    "Salmon with broccoli and butter",
    "Salmon with sweet pepper and tomatoes",
    "Turkey with cabbage and mushrooms",
    "Beef with cabbage and mushrooms",
]

NAMES_HE = [
    "חביתה עם תרד וצ׳דר",
    "ביצי עין עם פטריות ועגבניות",
    "גבינה לבנה עם תפוח ושקדים",
    "יוגורט עם בננה ושיבולת שועל",
    "חביתת גבינה לבנה ועשבי תיבול",
    "לביבות שיבולת שועל ובננה",
    "שקשוקה עם פלפל",
    "גבינה לבנה עם מלפפון וביצה",
    "חזה עוף עם ברוקולי ושום",
    "עוף עם פטריות ברוטב יוגורט",
    "עוף עם חציל ועגבניות",
    "עוף עם גרגרי חומוס ברוטב עגבניות",
    "עוף עם אורז מלא ופלפל",
    "קציצות עוף וקישוא",
    "הודו עם פטריות ותרד",
    "הודו עם עדשים",
    "הודו עם קישוא ופלפל",
    "כדורי הודו עם עגבניות",
    "סלמון אפוי עם קישואים",
    "סלמון עם תרד ויוגורט",
    "סלמון עם אורז מלא וברוקולי",
    "דג לבן עם עגבניות ושמן זית",
    "דג לבן עם מחית ברוקולי",
    "טונה עם שעועית ועגבניות",
    "שרימפס עם שום וקישוא",
    "שרימפס עם אורז מלא ופלפל",
    "בקר עם פטריות ובצל",
    "בקר עם כרוב ועגבניות",
    "בקר עם אורז ופלפל",
    "בקר עם עדשים וגזר",
    "בקר עם חציל ושום",
    "בקר עם כוסמת ופטריות",
    "סלט חומוס, מלפפון ועגבניות",
    "סלט אבוקדו וביצה",
    "סלט עוף ואבוקדו",
    "סלט טונה וביצה",
    "סלט שרימפס ואבוקדו",
    "סלט גבינה לבנה ועגבניות",
    "טופו עם ברוקולי ופטריות",
    "טופו עם חציל ועגבניות",
    "גרגרי חומוס עם קישוא ופלפל",
    "עדשים עם עגבניות ותרד",
    "שעועית שחורה עם אורז",
    "חציל אפוי עם גרגרי חומוס",
    "כוסמת עם פטריות ובצל",
    "קוסקוס עם גרגרי חומוס וירקות",
    "פסטה עם ברוקולי ופרמזן",
    "פסטה עם טונה ועגבניות",
    "מרק ירקות ועדשים",
    "מרק עוף ואורז",
    "מרק עגבניות עם שעועית שחורה",
    "מרק ירקות עם הודו",
    "מרק פטריות וכוסמת",
    "חביתה עם קישוא ועגבניות",
    "חביתה עם פטריות ואבוקדו",
    "ביצי עין עם תרד ופלפל",
    "שקשוקה עם קישוא",
    "חביתה עם ברוקולי וצ׳דר",
    "ביצי עין עם אבוקדו ועגבניות",
    "שקשוקה עם פטריות",
    "חביתה עם הודו ותרד",
    "סלט טונה ומלפפון",
    "סלט ביצה, מלפפון ועגבניות",
    "סלט הודו ומלפפון",
    "סלט סלמון ואבוקדו",
    "סלט בקר ופלפל מתוק",
    "סלט הודו וביצה",
    "סלט סלמון וביצה",
    "סלט אבוקדו, עגבניות ומלפפון",
    "הודו ברוטב שמנת חמוצה ופטריות",
    "הודו עם אבוקדו ותרד",
    "הודו עם קישוא וצ׳דר",
    "הודו עם עגבניות ופטריות",
    "בקר עם קישוא ופלפל",
    "בקר עם תרד וצ׳דר",
    "בקר ברוטב שמנת חמוצה ופטריות",
    "בקר עם אבוקדו ועגבניות",
    "סלמון עם תרד ואבוקדו",
    "סלמון עם פטריות וצ׳דר",
    "סלמון עם ברוקולי וחמאה",
    "סלמון עם פלפל ועגבניות",
    "הודו עם כרוב ופטריות",
    "בקר עם כרוב ופטריות",
]

LEGACY_NAMES_EN = {
    "Курица с рисом и овощами": "Chicken with rice and vegetables",
    "Лосось с картофелем": "Salmon with potatoes",
    "Паста с говядиной": "Pasta with beef",
    "Индейка с кускусом": "Turkey with couscous",
    "Чечевичное рагу": "Lentil stew",
    "Курица с овощами": "Chicken with vegetables",
    "Белая рыба с рисом": "White fish with rice",
    "Говядина с гречкой": "Beef with buckwheat",
    "Паста с овощами": "Pasta with vegetables",
    "Курица с картофелем": "Chicken with potatoes",
}

LEGACY_NAMES_HE = {
    "Курица с рисом и овощами": "עוף עם אורז וירקות",
    "Лосось с картофелем": "סלמון עם תפוחי אדמה",
    "Паста с говядиной": "פסטה עם בקר",
    "Индейка с кускусом": "הודו עם קוסקוס",
    "Чечевичное рагу": "תבשיל עדשים",
    "Курица с овощами": "עוף עם ירקות",
    "Белая рыба с рисом": "דג לבן עם אורז",
    "Говядина с гречкой": "בקר עם כוסמת",
    "Паста с овощами": "פסטה עם ירקות",
    "Курица с картофелем": "עוף עם תפוחי אדמה",
}


def read_foods(language: str) -> dict[str, str]:
    return json.loads((OUTPUT / f"foods_{language}.json").read_text(encoding="utf-8"))


def join_items(items: list[str], language: str) -> str:
    if not items:
        return "the listed ingredients" if language == "en" else "המרכיבים הרשומים"
    if len(items) == 1:
        return items[0]
    connector = " and " if language == "en" else " ו"
    return ", ".join(items[:-1]) + connector + items[-1]


def localized_ingredient_names(recipe: dict, foods: dict[str, str]) -> list[str]:
    ignored = {"Оливковое масло", "Сливочное масло", "Лимон", "Лук", "Чеснок"}
    result = []
    for ingredient in recipe["ingredients"]:
        source = ingredient["name"]
        if source in ignored:
            continue
        value = foods.get(source, source)
        if value not in result:
            result.append(value)
    return result[:4]


def localized_description(recipe: dict, language: str, foods: dict[str, str]) -> str:
    name = recipe["name"].lower()
    ingredients = join_items(localized_ingredient_names(recipe, foods), language)
    if language == "en":
        if "салат" in name:
            return f"A fresh, balanced salad with {ingredients}."
        if "суп" in name:
            return f"A warming homemade soup with {ingredients}."
        if any(word in name for word in ("омлет", "яичниц", "шакшук", "творог", "йогурт", "оладьи")):
            return f"A nutritious breakfast with {ingredients}."
        return f"A balanced family dish with {ingredients}."
    if "салат" in name:
        return f"סלט טרי ומאוזן עם {ingredients}."
    if "суп" in name:
        return f"מרק ביתי ומחמם עם {ingredients}."
    if any(word in name for word in ("омлет", "яичниц", "шакшук", "творог", "йогурт", "оладьи")):
        return f"ארוחת בוקר מזינה עם {ingredients}."
    return f"מנה משפחתית מאוזנת עם {ingredients}."


def localized_instructions(recipe: dict, language: str) -> str:
    name = recipe["name"].lower()
    if language == "en":
        if "салат" in name:
            return (
                "1. Cook any meat, fish, shrimp, or eggs in the recipe until fully done, then cool slightly.\n"
                "2. Wash and chop the vegetables and the remaining ingredients.\n"
                "3. Combine everything, add the dressing, and serve immediately."
            )
        if "суп" in name:
            return (
                "1. Wash and chop all ingredients.\n"
                "2. Lightly sauté the onion and firm vegetables.\n"
                "3. Add the remaining ingredients and water; simmer until the vegetables, grains, and protein are fully cooked."
            )
        if "омлет" in name:
            return (
                "1. Chop the vegetables and cook them briefly in a lightly oiled pan.\n"
                "2. Beat the eggs, pour them into the pan, and add the remaining ingredients.\n"
                "3. Cover and cook until the eggs are fully set."
            )
        if "яичниц" in name:
            return (
                "1. Chop and sauté the vegetables until tender.\n"
                "2. Add the eggs to the pan.\n"
                "3. Cook until the whites are fully set, then serve."
            )
        if "шакшук" in name:
            return (
                "1. Chop and sauté the vegetables until tender.\n"
                "2. Add the tomatoes and simmer to a thick sauce.\n"
                "3. Make wells, add the eggs, cover, and cook until the whites are fully set."
            )
        if "оладьи" in name:
            return (
                "1. Mash the banana and mix it with the oats and eggs.\n"
                "2. Form a thick batter.\n"
                "3. Cook small pancakes on both sides in a lightly greased pan until fully done."
            )
        if "творог" in name or "йогурт" in name:
            return (
                "1. Wash and cut the fruit or vegetables.\n"
                "2. Divide the dairy base between bowls and add the remaining ingredients.\n"
                "3. Mix gently and serve."
            )
        if "паста" in name:
            return (
                "1. Cook the pasta according to the package directions.\n"
                "2. Prepare the vegetables and protein in a pan until fully cooked.\n"
                "3. Combine with the pasta, heat through, and serve."
            )
        if "лосось" in name or "белая рыба" in name:
            return (
                "1. Heat the oven to 190°C and prepare the vegetables or side dish.\n"
                "2. Arrange the fish with the remaining ingredients in a baking dish.\n"
                "3. Bake until the fish is fully cooked and flakes easily; serve with the prepared side."
            )
        return (
            "1. Prepare all ingredients; cook any dry grains or legumes according to the package directions.\n"
            "2. Cut the protein and vegetables into even pieces.\n"
            "3. Cook the protein thoroughly, add the vegetables, and continue until tender. Combine with the side dish and serve."
        )

    if "салат" in name:
        return (
            "1. בשלו היטב כל בשר, דג, שרימפס או ביצים שבמתכון, וצננו מעט.\n"
            "2. שטפו וחתכו את הירקות ואת שאר המרכיבים.\n"
            "3. ערבבו הכול, הוסיפו את הרוטב והגישו מיד."
        )
    if "суп" in name:
        return (
            "1. שטפו וחתכו את כל המרכיבים.\n"
            "2. טגנו קלות את הבצל ואת הירקות הקשים.\n"
            "3. הוסיפו את שאר המרכיבים ומים, ובשלו עד שהירקות, הדגנים והחלבון מוכנים לחלוטין."
        )
    if "омлет" in name:
        return (
            "1. חתכו את הירקות וטגנו אותם קצרות במחבת משומנת קלות.\n"
            "2. טרפו את הביצים, צקו למחבת והוסיפו את שאר המרכיבים.\n"
            "3. כסו ובשלו עד שהביצים מוכנות לחלוטין."
        )
    if "яичниц" in name:
        return (
            "1. חתכו וטגנו את הירקות עד לריכוך.\n"
            "2. הוסיפו את הביצים למחבת.\n"
            "3. בשלו עד שהחלבונים יציבים לחלוטין והגישו."
        )
    if "шакшук" in name:
        return (
            "1. חתכו וטגנו את הירקות עד לריכוך.\n"
            "2. הוסיפו עגבניות ובשלו עד לקבלת רוטב סמיך.\n"
            "3. צרו גומות, הוסיפו ביצים, כסו ובשלו עד שהחלבונים מוכנים."
        )
    if "оладьи" in name:
        return (
            "1. מעכו את הבננה וערבבו עם שיבולת השועל והביצים.\n"
            "2. ערבבו לבלילה סמיכה.\n"
            "3. טגנו לביבות קטנות משני הצדדים במחבת משומנת קלות עד שהן מוכנות."
        )
    if "творог" in name or "йогурт" in name:
        return (
            "1. שטפו וחתכו את הפירות או הירקות.\n"
            "2. חלקו את בסיס החלב לקערות והוסיפו את שאר המרכיבים.\n"
            "3. ערבבו בעדינות והגישו."
        )
    if "паста" in name:
        return (
            "1. בשלו את הפסטה לפי הוראות האריזה.\n"
            "2. הכינו במחבת את הירקות ואת מקור החלבון עד לבישול מלא.\n"
            "3. ערבבו עם הפסטה, חממו יחד והגישו."
        )
    if "лосось" in name or "белая рыба" in name:
        return (
            "1. חממו תנור ל־190°C והכינו את הירקות או התוספת.\n"
            "2. סדרו את הדג ואת שאר המרכיבים בתבנית.\n"
            "3. אפו עד שהדג מוכן לחלוטין ומתפרק בקלות, והגישו עם התוספת."
        )
    return (
        "1. הכינו את כל המרכיבים; בשלו דגנים או קטניות יבשים לפי הוראות האריזה.\n"
        "2. חתכו את החלבון ואת הירקות לחתיכות אחידות.\n"
        "3. בשלו היטב את החלבון, הוסיפו את הירקות והמשיכו עד לריכוך. ערבבו עם התוספת והגישו."
    )


def legacy_source_records() -> list[dict[str, str]]:
    source = SEEDER.read_text(encoding="utf-8")
    patterns = [
        re.compile(
            r"case\s*'(?P<name>[^']+)':.*?"
            r"description:\s*'(?P<description>[^']*)',\s*"
            r"instructions:\s*'''(?P<instructions>.*?)'''",
            re.DOTALL,
        ),
        re.compile(
            r"name:\s*'(?P<name>[^']+)',\s*"
            r"description:\s*'(?P<description>[^']*)',\s*"
            r"instructions:\s*'''(?P<instructions>.*?)'''",
            re.DOTALL,
        ),
    ]
    records = []
    seen = set()
    for pattern in patterns:
        for match in pattern.finditer(source):
            name = match.group("name")
            record = (
                name,
                match.group("description").strip(),
                match.group("instructions").strip(),
            )
            if name not in LEGACY_NAMES_EN or record in seen:
                continue
            seen.add(record)
            records.append(
                {
                    "name": record[0],
                    "description": record[1],
                    "instructions": record[2],
                }
            )
    return records


def build(language: str, names: list[str]) -> dict[str, str]:
    recipes = json.loads(CATALOG.read_text(encoding="utf-8"))
    foods = read_foods(language)
    if len(recipes) != len(names):
        raise RuntimeError(f"Expected {len(names)} recipes, found {len(recipes)}")
    output: dict[str, str] = {}
    for recipe, localized_name in zip(recipes, names, strict=True):
        output[recipe["name"]] = localized_name
        output[recipe["description"]] = localized_description(recipe, language, foods)
        output[recipe["instructions"].strip()] = localized_instructions(recipe, language)

    legacy_names = LEGACY_NAMES_EN if language == "en" else LEGACY_NAMES_HE
    for recipe in legacy_source_records():
        output[recipe["name"]] = legacy_names[recipe["name"]]
        output[recipe["description"]] = (
            f"A balanced family recipe: {legacy_names[recipe['name']].lower()}."
            if language == "en"
            else f"מתכון משפחתי מאוזן: {legacy_names[recipe['name']]}."
        )
        generic = {
            "name": recipe["name"],
            "ingredients": [],
        }
        output[recipe["instructions"]] = localized_instructions(generic, language)
    return output


def main() -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for language, names in (("en", NAMES_EN), ("he", NAMES_HE)):
        destination = OUTPUT / f"recipes_{language}.json"
        destination.write_text(
            json.dumps(build(language, names), ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"{destination.relative_to(ROOT)}: written")


if __name__ == "__main__":
    main()
