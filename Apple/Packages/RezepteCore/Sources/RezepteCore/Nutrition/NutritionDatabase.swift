import Foundation

/// Kuratierte deutsche Basis-Nährwertdatenbank (Werte pro 100 g).
/// 1:1 portiert aus `src/data/nutritionDb.js`.
public enum NutritionDatabase {
    public static let builtIn: [NutritionEntry] = [
        // --- Pasta, Reis & Getreide ---
        NutritionEntry(id: "spaghetti", name: "Spaghetti (trocken)", aliases: ["spaghetti", "pasta", "nudeln", "penne", "fusilli", "tagliatelle", "rigatoni", "linguine", "macaroni"], kcal: 356, protein: 12.5, carbs: 71.0, fat: 1.5),
        NutritionEntry(id: "jasminreis", name: "Jasminreis (trocken)", aliases: ["jasminreis", "basmatireis", "reis", "langkornreis", "risottoreis", "arborio", "sushi-reis"], kcal: 350, protein: 7.0, carbs: 78.0, fat: 0.7),
        NutritionEntry(id: "weizenmehl", name: "Weizenmehl (Type 405)", aliases: ["mehl", "weizenmehl", "dinkelmehl", "type 405", "type 550", "type 630"], kcal: 348, protein: 10.0, carbs: 72.0, fat: 1.0),
        NutritionEntry(id: "vollkornmehl", name: "Vollkornmehl", aliases: ["vollkornmehl", "weizenvollkornmehl", "dinkelvollkornmehl"], kcal: 329, protein: 11.7, carbs: 60.0, fat: 2.0),
        NutritionEntry(id: "haferflocken", name: "Haferflocken", aliases: ["haferflocken", "zarte haferflocken", "kernige haferflocken"], kcal: 372, protein: 13.5, carbs: 58.7, fat: 7.0),
        NutritionEntry(id: "sauerteigbrot", name: "Sauerteigbrot / Bauernbrot", aliases: ["sauerteigbrot", "brot", "bauernbrot", "mischbrot", "vollkornbrot", "baguette", "ciabatta"], kcal: 245, protein: 8.0, carbs: 47.0, fat: 1.4, pieceGrams: 45),
        NutritionEntry(id: "toastbrot", name: "Toastbrot", aliases: ["toastbrot", "toast", "sandwichtoast"], kcal: 265, protein: 8.5, carbs: 49.0, fat: 3.5, pieceGrams: 28),
        NutritionEntry(id: "semmelbroesel", name: "Semmelbrösel / Paniermehl", aliases: ["semmelbrösel", "paniermehl", "panko"], kcal: 365, protein: 11.0, carbs: 73.0, fat: 2.5),
        NutritionEntry(id: "speisestaerke", name: "Speisestärke", aliases: ["speisestärke", "maisstärke", "stärke"], kcal: 355, protein: 0.3, carbs: 88.0, fat: 0.1),
        NutritionEntry(id: "couscous", name: "Couscous (trocken)", aliases: ["couscous", "bulgur"], kcal: 356, protein: 12.8, carbs: 72.4, fat: 0.6),
        NutritionEntry(id: "quinoa", name: "Quinoa (trocken)", aliases: ["quinoa"], kcal: 368, protein: 14.1, carbs: 64.2, fat: 6.1),
        NutritionEntry(id: "gnocchi", name: "Gnocchi (frisch)", aliases: ["gnocchi"], kcal: 165, protein: 4.0, carbs: 34.0, fat: 1.0),
        NutritionEntry(id: "tortilla", name: "Weizen-Tortilla / Wrap", aliases: ["tortilla", "wrap", "weizentortilla"], kcal: 305, protein: 8.0, carbs: 52.0, fat: 7.0, pieceGrams: 60),

        // --- Fleisch, Fisch & Eier ---
        NutritionEntry(id: "rinderhack", name: "Rinderhackfleisch", aliases: ["rinderhackfleisch", "rinderhack", "hackfleisch vom rind"], kcal: 215, protein: 20.0, carbs: 0, fat: 15.0),
        NutritionEntry(id: "hackfleisch_gemischt", name: "Hackfleisch (gemischt)", aliases: ["hackfleisch", "gemischtes hackfleisch", "hack", "faschiertes"], kcal: 245, protein: 18.5, carbs: 0, fat: 19.0),
        NutritionEntry(id: "haehnchenbrust", name: "Hähnchenbrustfilet", aliases: ["hähnchenbrust", "hähnchenbrustfilet", "hühnerbrust", "hähnchenfleisch", "hähnchen", "poulet", "putenbrust", "putenbrustfilet", "pute"], kcal: 110, protein: 23.0, carbs: 0, fat: 1.5, pieceGrams: 160),
        NutritionEntry(id: "rinderfilet", name: "Rinderfilet / Rindfleisch", aliases: ["rinderfilet", "rindfleisch", "rindersteak", "gulasch", "rindergulasch"], kcal: 145, protein: 22.0, carbs: 0, fat: 6.0),
        NutritionEntry(id: "schweinefilet", name: "Schweinefilet", aliases: ["schweinefilet", "schweinelende", "schweinefleisch", "schnitzel"], kcal: 120, protein: 22.0, carbs: 0, fat: 3.5),
        NutritionEntry(id: "speck", name: "Speck / Bacon / Pancetta", aliases: ["speck", "bacon", "pancetta", "bauchspeck", "schinkenwürfel", "guanciale"], kcal: 390, protein: 14.0, carbs: 0.5, fat: 37.0, pieceGrams: 15),
        NutritionEntry(id: "kochschinken", name: "Kochschinken", aliases: ["kochschinken", "schinken", "hinterschinken"], kcal: 115, protein: 19.0, carbs: 1.0, fat: 3.5, pieceGrams: 25),
        NutritionEntry(id: "lachs", name: "Lachsfilet (frisch)", aliases: ["lachs", "lachsfilet", "räucherlachs"], kcal: 208, protein: 20.0, carbs: 0, fat: 13.5, pieceGrams: 150),
        NutritionEntry(id: "thunfisch", name: "Thunfisch (im eigenen Saft)", aliases: ["thunfisch", "thunfischfilet"], kcal: 112, protein: 25.5, carbs: 0, fat: 1.0, pieceGrams: 150),
        NutritionEntry(id: "garnelen", name: "Garnelen / Shrimps", aliases: ["garnelen", "shrimps", "riesengarnelen", "scampi"], kcal: 99, protein: 21.0, carbs: 0.5, fat: 1.2),
        NutritionEntry(id: "eier", name: "Ei (Größe M)", aliases: ["ei", "eier", "hühnerei", "hühnereier", "eigelb", "eiweiß"], kcal: 143, protein: 12.6, carbs: 0.7, fat: 9.5, pieceGrams: 60),

        // --- Tofu & Hülsenfrüchte ---
        NutritionEntry(id: "tofu", name: "Tofu (natur)", aliases: ["tofu", "naturtofu", "räuchertofu", "seidentofu"], kcal: 125, protein: 13.0, carbs: 2.0, fat: 7.0),
        NutritionEntry(id: "rote_linsen", name: "Rote Linsen (trocken)", aliases: ["rote linsen", "linsen", "berg-linsen", "berglinsen", "belugalinsen", "tellerlinsen"], kcal: 335, protein: 25.0, carbs: 52.0, fat: 1.5),
        NutritionEntry(id: "kichererbsen", name: "Kichererbsen (gekocht / Dose)", aliases: ["kichererbsen"], kcal: 128, protein: 7.0, carbs: 18.0, fat: 2.5, pieceGrams: 240),
        NutritionEntry(id: "kidneybohnen", name: "Kidneybohnen (Dose)", aliases: ["kidneybohnen", "schwarze bohnen", "weiße bohnen", "bohnen"], kcal: 105, protein: 7.5, carbs: 16.0, fat: 0.6, pieceGrams: 240),

        // --- Milchprodukte & Käse ---
        NutritionEntry(id: "milch", name: "Vollmilch (3,5 %)", aliases: ["milch", "vollmilch", "frischmilch", "kuhmilch"], kcal: 64, protein: 3.3, carbs: 4.8, fat: 3.5),
        NutritionEntry(id: "hafermilch", name: "Hafermilch / Pflanzendrink", aliases: ["hafermilch", "haferdrink", "mandelmilch", "sojamilch"], kcal: 46, protein: 1.0, carbs: 7.0, fat: 1.5),
        NutritionEntry(id: "butter", name: "Butter", aliases: ["butter", "süßrahmbutter", "butterschmalz", "ghee"], kcal: 741, protein: 0.7, carbs: 0.6, fat: 82.0),
        NutritionEntry(id: "sahne", name: "Schlagsahne (30 %)", aliases: ["sahne", "schlagsahne", "obers", "rahm", "koch sahne", "kochsahne"], kcal: 293, protein: 2.4, carbs: 3.2, fat: 30.0),
        NutritionEntry(id: "creme_fraiche", name: "Crème fraîche", aliases: ["crème fraîche", "creme fraiche", "schmand", "saure sahne", "sauerrahm"], kcal: 292, protein: 2.4, carbs: 2.8, fat: 30.0),
        NutritionEntry(id: "joghurt", name: "Naturjoghurt (3,5 %)", aliases: ["joghurt", "naturjoghurt", "griechischer joghurt"], kcal: 68, protein: 3.8, carbs: 4.5, fat: 3.8),
        NutritionEntry(id: "quark", name: "Magerquark / Speisequark", aliases: ["quark", "magerquark", "speisequark", "topfen", "skyr"], kcal: 72, protein: 12.0, carbs: 4.0, fat: 0.5),
        NutritionEntry(id: "frischkaese", name: "Frischkäse", aliases: ["frischkäse", "philadelphia", "ricotta", "mascarpone"], kcal: 240, protein: 6.0, carbs: 3.5, fat: 22.5),
        NutritionEntry(id: "parmesan", name: "Parmesan (Parmigiano-Reggiano)", aliases: ["parmesan", "parmigiano", "grana padano", "pecorino", "hartkäse"], kcal: 392, protein: 35.5, carbs: 0, fat: 26.0),
        NutritionEntry(id: "feta", name: "Feta / Schafskäse", aliases: ["feta", "schafskäse", "hirtenkäse"], kcal: 264, protein: 14.2, carbs: 1.0, fat: 21.5),
        NutritionEntry(id: "mozzarella", name: "Mozzarella", aliases: ["mozzarella", "burrata"], kcal: 255, protein: 18.5, carbs: 1.0, fat: 19.5, pieceGrams: 125),
        NutritionEntry(id: "gouda", name: "Gouda / Reibekäse", aliases: ["gouda", "käse", "reibekäse", "geriebener käse", "emmentaler", "cheddar", "bergkäse"], kcal: 356, protein: 25.0, carbs: 0, fat: 27.5, pieceGrams: 30),
        NutritionEntry(id: "kokosmilch", name: "Kokosmilch (Dose)", aliases: ["kokosmilch", "kokoscreme"], kcal: 185, protein: 1.8, carbs: 3.0, fat: 18.5, pieceGrams: 400),

        // --- Öle, Fette & Saucen ---
        NutritionEntry(id: "olivenoel", name: "Olivenöl", aliases: ["olivenöl", "öl", "pflanzenöl", "rapsöl", "sonnenblumenöl", "bratöl", "sesamöl", "kokosöl"], kcal: 884, protein: 0, carbs: 0, fat: 100.0),
        NutritionEntry(id: "tomatenmark", name: "Tomatenmark", aliases: ["tomatenmark", "tomatenpüree"], kcal: 82, protein: 4.3, carbs: 15.0, fat: 0.5),
        NutritionEntry(id: "tomaten_dose", name: "Gehackte Tomaten (Dose / Passata)", aliases: ["gehackte tomaten", "stückige tomaten", "dosentomaten", "passierte tomaten", "passata", "geschälte tomaten", "tomatensauce"], kcal: 28, protein: 1.2, carbs: 4.5, fat: 0.3, pieceGrams: 400),
        NutritionEntry(id: "currypaste", name: "Rote Currypaste", aliases: ["rote currypaste", "currypaste", "grüne currypaste", "gelbe currypaste"], kcal: 120, protein: 3.5, carbs: 16.0, fat: 4.5),
        NutritionEntry(id: "sojasauce", name: "Sojasauce", aliases: ["sojasauce", "sojasoße", "tamari"], kcal: 60, protein: 8.0, carbs: 5.0, fat: 0.1),
        NutritionEntry(id: "fischsauce", name: "Fischsauce", aliases: ["fischsauce", "fischsoße"], kcal: 35, protein: 5.0, carbs: 3.5, fat: 0),
        NutritionEntry(id: "gemuesebruehe", name: "Gemüsebrühe (zubereitet)", aliases: ["gemüsebrühe", "brühe", "hühnerbrühe", "rinderbrühe", "fond", "gemüsefond"], kcal: 8, protein: 0.4, carbs: 1.0, fat: 0.2),
        NutritionEntry(id: "rotwein", name: "Rotwein / Weißwein (zum Kochen)", aliases: ["rotwein", "weißwein", "wein"], kcal: 82, protein: 0.1, carbs: 2.5, fat: 0),
        NutritionEntry(id: "essig", name: "Essig / Balsamico", aliases: ["essig", "balsamico", "apfelessig", "weißweinessig", "rotweinessig", "reisessig"], kcal: 25, protein: 0.1, carbs: 5.0, fat: 0),
        NutritionEntry(id: "senf", name: "Senf", aliases: ["senf", "dijonsenf"], kcal: 110, protein: 5.5, carbs: 6.0, fat: 6.5),
        NutritionEntry(id: "honig", name: "Honig / Ahornsirup", aliases: ["honig", "ahornsirup", "agavendicksaft"], kcal: 304, protein: 0.3, carbs: 82.0, fat: 0),
        NutritionEntry(id: "zwetschgenroester", name: "Zwetschgenröster / Pflaumenkompott", aliases: ["zwetschgenröster", "pflaumenkompott", "apfelmus", "kompott", "marmelade", "konfitüre"], kcal: 115, protein: 0.6, carbs: 27.0, fat: 0.2),

        // --- Gemüse ---
        NutritionEntry(id: "zwiebel", name: "Zwiebel", aliases: ["zwiebel", "zwiebeln", "rote zwiebel", "schalotte", "schalotten"], kcal: 40, protein: 1.1, carbs: 9.0, fat: 0.1, pieceGrams: 80),
        NutritionEntry(id: "fruehlingszwiebel", name: "Frühlingszwiebel / Lauchzwiebel", aliases: ["frühlingszwiebel", "frühlingszwiebeln", "lauchzwiebel", "lauchzwiebeln"], kcal: 32, protein: 1.8, carbs: 6.5, fat: 0.2, pieceGrams: 20),
        NutritionEntry(id: "knoblauch", name: "Knoblauch", aliases: ["knoblauch", "knoblauchzehe", "knoblauchzehen"], kcal: 149, protein: 6.4, carbs: 33.0, fat: 0.5, pieceGrams: 4),
        NutritionEntry(id: "karotte", name: "Karotte / Möhre", aliases: ["karotte", "karotten", "möhre", "möhren", "rüebli"], kcal: 41, protein: 0.9, carbs: 9.6, fat: 0.2, pieceGrams: 80),
        NutritionEntry(id: "staudensellerie", name: "Staudensellerie / Sellerie", aliases: ["staudensellerie", "sellerie", "stangensellerie", "knollensellerie"], kcal: 19, protein: 0.8, carbs: 3.0, fat: 0.2, pieceGrams: 50),
        NutritionEntry(id: "paprika", name: "Paprika (rot / gelb / grün)", aliases: ["paprika", "rote paprika", "gelbe paprika", "grüne paprika", "paprikaschote", "paprikaschoten"], kcal: 31, protein: 1.0, carbs: 6.0, fat: 0.3, pieceGrams: 160),
        NutritionEntry(id: "tomate", name: "Tomate (frisch)", aliases: ["tomate", "tomaten", "cherrytomaten", "kirschtomaten", "rispentomaten"], kcal: 18, protein: 0.9, carbs: 3.5, fat: 0.2, pieceGrams: 110),
        NutritionEntry(id: "zucchini", name: "Zucchini", aliases: ["zucchini"], kcal: 17, protein: 1.2, carbs: 3.1, fat: 0.3, pieceGrams: 200),
        NutritionEntry(id: "aubergine", name: "Aubergine", aliases: ["aubergine", "auberginen"], kcal: 25, protein: 1.0, carbs: 5.9, fat: 0.2, pieceGrams: 250),
        NutritionEntry(id: "brokkoli", name: "Brokkoli", aliases: ["brokkoli", "blumenkohl"], kcal: 34, protein: 2.8, carbs: 6.6, fat: 0.4, pieceGrams: 350),
        NutritionEntry(id: "spinat", name: "Spinat (frisch / TK)", aliases: ["spinat", "babyspinat", "blattspinat"], kcal: 23, protein: 2.9, carbs: 3.6, fat: 0.4),
        NutritionEntry(id: "champignons", name: "Champignons / Pilze", aliases: ["champignons", "pilze", "braune champignons", "steinpilze", "shiitake"], kcal: 22, protein: 3.1, carbs: 3.3, fat: 0.3, pieceGrams: 25),
        NutritionEntry(id: "kartoffeln", name: "Kartoffeln", aliases: ["kartoffel", "kartoffeln", "süßkartoffel", "süßkartoffeln"], kcal: 77, protein: 2.0, carbs: 17.0, fat: 0.1, pieceGrams: 100),
        NutritionEntry(id: "bambussprossen", name: "Bambussprossen", aliases: ["bambussprossen", "bambus"], kcal: 20, protein: 2.0, carbs: 3.0, fat: 0.2, pieceGrams: 180),
        NutritionEntry(id: "zuckerschoten", name: "Zuckerschoten / Erbsen", aliases: ["zuckerschoten", "erbsen", "grüne bohnen"], kcal: 42, protein: 2.8, carbs: 7.5, fat: 0.2),
        NutritionEntry(id: "gurke", name: "Gurke / Salatgurke", aliases: ["gurke", "salatgurke"], kcal: 15, protein: 0.7, carbs: 3.6, fat: 0.1, pieceGrams: 300),
        NutritionEntry(id: "avocado", name: "Avocado", aliases: ["avocado", "avocados"], kcal: 160, protein: 2.0, carbs: 8.5, fat: 14.7, pieceGrams: 150),
        NutritionEntry(id: "ingwer", name: "Ingwer (frisch)", aliases: ["ingwer", "frischer ingwer"], kcal: 80, protein: 1.8, carbs: 17.8, fat: 0.8, pieceGrams: 25),
        NutritionEntry(id: "chili", name: "Chili / Peperoni", aliases: ["chili", "chilischote", "peperoni"], kcal: 40, protein: 1.9, carbs: 8.8, fat: 0.4, pieceGrams: 15),
        NutritionEntry(id: "kuerbis", name: "Hokkaido-Kürbis", aliases: ["kürbis", "hokkaido", "butternut"], kcal: 45, protein: 1.5, carbs: 9.0, fat: 0.4),
        NutritionEntry(id: "lauch", name: "Lauch / Porree", aliases: ["lauch", "porree"], kcal: 31, protein: 1.5, carbs: 6.5, fat: 0.3, pieceGrams: 180),
        NutritionEntry(id: "mais", name: "Mais (Dose)", aliases: ["mais", "zuckermais"], kcal: 86, protein: 3.2, carbs: 19.0, fat: 1.2, pieceGrams: 140),

        // --- Obst, Nüsse & Backzutaten ---
        NutritionEntry(id: "zitrone", name: "Zitrone / Zitronensaft", aliases: ["zitrone", "zitronensaft", "zitronenabrieb"], kcal: 29, protein: 1.1, carbs: 9.3, fat: 0.3, pieceGrams: 60),
        NutritionEntry(id: "limette", name: "Limette / Limettensaft", aliases: ["limette", "limettensaft", "limetten"], kcal: 30, protein: 0.7, carbs: 10.5, fat: 0.2, pieceGrams: 50),
        NutritionEntry(id: "apfel", name: "Apfel", aliases: ["apfel", "äpfel"], kcal: 52, protein: 0.3, carbs: 13.8, fat: 0.2, pieceGrams: 150),
        NutritionEntry(id: "banane", name: "Banane", aliases: ["banane", "bananen"], kcal: 89, protein: 1.1, carbs: 22.8, fat: 0.3, pieceGrams: 120),
        NutritionEntry(id: "rosinen", name: "Rosinen / Sultaninen", aliases: ["rosinen", "sultaninen", "cranberries"], kcal: 299, protein: 3.1, carbs: 79.2, fat: 0.5),
        NutritionEntry(id: "zucker", name: "Zucker / Puderzucker", aliases: ["zucker", "puderzucker", "staubzucker", "brauner zucker", "rohrzucker", "vanillezucker", "palmzucker"], kcal: 400, protein: 0, carbs: 100.0, fat: 0),
        NutritionEntry(id: "schokolade", name: "Zartbitterschokolade", aliases: ["schokolade", "zartbitterschokolade", "kuvertüre", "schokodrops"], kcal: 545, protein: 6.0, carbs: 46.0, fat: 35.0),
        NutritionEntry(id: "kakao", name: "Backkakao", aliases: ["kakao", "backkakao", "kakaopulver"], kcal: 228, protein: 19.6, carbs: 14.0, fat: 13.7),
        NutritionEntry(id: "mandeln", name: "Mandeln / Nüsse", aliases: ["mandeln", "walnüsse", "cashews", "cashewkerne", "erdnüsse", "pinienkerne", "haselnüsse"], kcal: 580, protein: 21.0, carbs: 10.0, fat: 50.0),
        NutritionEntry(id: "backpulver", name: "Backpulver / Natron", aliases: ["backpulver", "natron", "hefe", "trockenhefe"], kcal: 97, protein: 0.1, carbs: 24.0, fat: 0),

        // --- Kräuter, Gewürze & Flüssigkeiten ---
        NutritionEntry(id: "wasser", name: "Wasser / Mineralwasser", aliases: ["wasser", "mineralwasser", "sprudel", "sprudelwasser", "kaltes wasser", "heißes wasser"], kcal: 0, protein: 0, carbs: 0, fat: 0),
        NutritionEntry(id: "salz", name: "Salz / Pfeffer", aliases: ["salz", "meersalz", "pfeffer", "schwarzer pfeffer", "salz und pfeffer"], kcal: 0, protein: 0, carbs: 0, fat: 0),
        NutritionEntry(id: "kraeuter", name: "Frische Kräuter (Basilikum, Petersilie, Koriander)", aliases: ["basilikum", "thai-basilikum", "petersilie", "koriander", "schnittlauch", "thymian", "rosmarin", "oregano", "minze", "dill", "kaffir-limettenblätter", "lorbeerblatt"], kcal: 25, protein: 3.0, carbs: 3.0, fat: 0.6, pieceGrams: 20),
        NutritionEntry(id: "gewuerze", name: "Gewürze (Paprika, Kreuzkümmel, Zimt, Kurkuma)", aliases: ["paprikapulver", "kreuzkümmel", "cumin", "zimt", "kurkuma", "currypulver", "muskat", "muskatnuss", "chiliflocken", "cayennepfeffer", "italienische kräuter", "garam masala"], kcal: 280, protein: 11.0, carbs: 50.0, fat: 10.0)
    ]
}
