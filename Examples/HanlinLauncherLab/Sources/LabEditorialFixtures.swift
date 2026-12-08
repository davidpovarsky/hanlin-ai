// Editorial answers for Hanlin Launcher Lab. No new renderer or SDK dependency.
import Foundation

enum LabEditorialFixtures {
    static let editorialSolar = #"""
    # מסע אל מערכת השמש 🌌

    מערכת השמש היא השכונה הקוסמית שלנו: השמש במרכז, ושמונה כוכבי לכת המקיפים אותה. ארבעת כוכבי הלכת הקרובים אל השמש הם עולמות סלעיים; ארבעת הרחוקים גדולים בהרבה ומורכבים בעיקר מגזים ומחומרים נדיפים.

    ```openui-lang renderTarget=swiftui
    root = Stack([Image("תצלומי חלליות של כוכבי הלכת במערכת השמש","https://assets.science.nasa.gov/dynamicimage/assets/science/psd/photojournal/pia/pia01/pia01341/PIA01341.jpg?crop=faces%2Cfocalpoint&fit=clip&h=2445&w=2000")])
    ```

    *מונטאז׳ תצלומים של NASA/JPL. הגדלים והמרחקים בתמונה אינם כולם באותו קנה מידה.*

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Card([Stack([BoldText("number","4.6 מיליארד","גיל מערכת השמש בשנים, בקירוב","metric")])]),Card([Stack([BoldText("number","8","כוכבי לכת","metric")])])],"row","s","stretch","start",true),Stack([Card([Stack([BoldText("number","230 מיליון","שנים להקפת מרכז הגלקסיה, בקירוב","metric")])]),Card([Stack([BoldText("number","5","כוכבי לכת ננסיים המוכרים רשמית","metric")])])],"row","s","stretch","start",true)])
    ```

    ## 1. הכירו את שמונת כוכבי הלכת

    כוכבי הלכת מוצגים לפי סדר מרחקם מהשמש. לצד כל תמונה מופיע נתון אחד שעוזר להבין מה מיוחד באותו עולם.

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Stack([Image("חמה","https://science.nasa.gov/wp-content/uploads/2024/03/pia15162-mercury-basins-messenger-16x9-1.jpg?w=1024"),TextContent("**חמה · Mercury**","large-heavy"),TextContent("כוכב לכת סלעי","small"),BoldText("number","88 ימים"),TextContent("השנה הקצרה ביותר. פני השטח סלעיים ומכוסים מכתשים.")]),Stack([Image("נוגה","https://science.nasa.gov/wp-content/uploads/2024/03/venus-mariner-10-pia23791-fig2-16x9-1.jpg?w=1024"),TextContent("**נוגה · Venus**","large-heavy"),TextContent("כוכב לכת סלעי","small"),BoldText("number","464°C"),TextContent("אטמוספירה עשירה בפחמן דו־חמצני כולאת חום. נוגה חם יותר מחמה.")])],"row","s","stretch","start",true),Stack([Stack([Image("כדור הארץ","https://science.nasa.gov/wp-content/uploads/2024/03/blue-marble-apollo-17-16x9-1.jpg?w=1024"),TextContent("**כדור הארץ · Earth**","large-heavy"),TextContent("כוכב לכת סלעי","small"),BoldText("number","71%"),TextContent("בערך 71% מפני כדור הארץ מכוסים מים. זהו העולם היחיד שבו ידוע שקיימים חיים.")]),Stack([Image("מאדים","https://science.nasa.gov/wp-content/uploads/2024/03/mars-full-globe-16x9-1.jpg?w=1024"),TextContent("**מאדים · Mars**","large-heavy"),TextContent("כוכב לכת סלעי","small"),BoldText("number","687 ימים"),TextContent("אורכה של שנה במאדים. עולם קר, בעל אטמוספירה דלילה, הרים וקניונים גדולים.")])],"row","s","stretch","start",true),Stack([Stack([Image("צדק","https://science.nasa.gov/wp-content/uploads/2024/03/jupiter-marble-pia22946-16x9-1.jpg?w=1024"),TextContent("**צדק · Jupiter**","large-heavy"),TextContent("ענק גזים","small"),BoldText("number","142,984 ק״מ"),TextContent("קוטרו בקו המשווה. ענק מערכת השמש, ובאטמוספירה שלו סערות רחבות ממדים.")]),Stack([Image("שבתאי","https://science.nasa.gov/wp-content/uploads/2023/05/saturn-farewell-pia21345-sse-banner-1920x640-1.jpg?w=1024"),TextContent("**שבתאי · Saturn**","large-heavy"),TextContent("ענק גזים","small"),BoldText("number","כ־29.4 שנים"),TextContent("אורכה של שנה בשבתאי במונחי כדור הארץ. טבעותיו מורכבות בעיקר מחלקיקי קרח.")])],"row","s","stretch","start",true),Stack([Stack([Image("אורנוס","https://science.nasa.gov/wp-content/uploads/2024/03/uranus-pia18182-16x9-1.jpg?w=1024"),TextContent("**אורנוס · Uranus**","large-heavy"),TextContent("ענק קרח","small"),BoldText("number","97.8°"),TextContent("נטיית ציר הסיבוב. כוכב הלכת מסתובב כמעט על צדו, ביחס למישור ההקפה.")]),Stack([Image("נפטון","https://science.nasa.gov/wp-content/uploads/2024/03/pia01492-neptune-full-disk-16x9-1.jpg?w=1024"),TextContent("**נפטון · Neptune**","large-heavy"),TextContent("ענק קרח","small"),BoldText("number","כ־4.5 מיליארד ק״מ"),TextContent("מרחקו הממוצע מן השמש. זהו כוכב הלכת הרחוק ביותר במערכת השמש.")])],"row","s","stretch","start",true)])
    ```

    *תמונות: [NASA — About the Planets](https://science.nasa.gov/solar-system/planets/). הצבעים עשויים להיות מעובדים כדי להבליט פרטים. התמונות אינן השוואת קנה מידה.*

    ## 2. כמה גדולים כוכבי הלכת?

    כדי להשוות באופן הוגן, נשתמש בקטרים בקו המשווה ובמרחקים ממוצעים. צדק רחב יותר מכדור הארץ בערך פי 11.2, בעוד שקוטרו של חמה קטן מחצי מקוטר כדור הארץ.

    ```openui-lang renderTarget=swiftui
    root = Stack([Table([Col("כוכב לכת",["חמה","נוגה","כדור הארץ","מאדים","צדק","שבתאי","אורנוס","נפטון"]),Col("קוטר בק״מ",[4879,12104,12756,6792,142984,120536,51118,49528],"number"),Col("מרחק מהשמש (מיליון ק״מ)",[57.9,108.2,149.6,228.0,778.5,1432.0,2867.0,4515.0],"number"),Col("הקפה בימים",[88,224.7,365.2,687,4331,10747,30589,90560],"number")])])
    ```

    ### השוואת גדלים

    ```openui-lang renderTarget=swiftui
    root = Stack([HorizontalBarChart(["צדק","שבתאי","אורנוס","נפטון","כדור הארץ","נוגה","מאדים","חמה"],[Series("קוטר",[142984,120536,51118,49528,12756,12104,6792,4879])],"grouped",null,"ק״מ")])
    ```

    ### המרחק מהשמש

    ```openui-lang renderTarget=swiftui
    root = Stack([LineChart(["חמה","נוגה","כדור הארץ","מאדים","צדק","שבתאי","אורנוס","נפטון"],[Series("מרחק",[57.9,108.2,149.6,228.0,778.5,1432.0,2867.0,4515.0])],"linear",null,"מיליון ק״מ",260)])
    ```

    הציר האופקי מציג את כוכבי הלכת לפי סדרם, לא את המרחק הגאומטרי ביניהם. הגרף ממחיש שהמרחקים החיצוניים גדולים מאוד ביחס למסלולים הפנימיים: נפטון רחוק מהשמש בערך פי 30 מכדור הארץ.

    ## 3. למה נוגה חם כל כך?

    מרחק מן השמש אינו הגורם היחיד לטמפרטורה. הרכב האטמוספירה, לחץ האוויר ויכולת לכידת החום משפיעים מאוד על תנאי העולם.

    ```openui-lang renderTarget=swiftui
    root = Stack([BarChart(["חמה","נוגה","כדור הארץ","מאדים","צדק","שבתאי","אורנוס","נפטון"],[Series("טמפרטורה ממוצעת",[167,464,15,-65,-110,-140,-195,-200])],"grouped",null,"°C",260)])
    ```

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Image("נוגה","https://science.nasa.gov/wp-content/uploads/2024/03/venus-mariner-10-pia23791-fig2-16x9-1.jpg?w=1024"),Stack([TextContent("החם ביותר","small"),BoldText("number","464°C","נוגה"),TextContent("אפקט חממה עוצמתי גורם לטמפרטורה גבוהה במיוחד.")])],"row","s","stretch","start",true),Separator(),Stack([Image("נפטון","https://science.nasa.gov/wp-content/uploads/2024/03/pia01492-neptune-full-disk-16x9-1.jpg?w=1024"),Stack([TextContent("הקר ביותר בטבלה","small"),BoldText("number","−200°C","נפטון"),TextContent("במרחק עצום מן השמש מתקבלת מעט קרינת שמש.")])],"row","s","stretch","start",true)])
    ```

    בענקי הגזים והקרח הנתונים הם ערכי ייחוס באטמוספירה, ולא מדידות על פני קרקע מוצקה. לכן יש לקרוא את ההשוואה בהקשר הנכון.

    ## 4. מה למדנו?

    מערכת השמש מגוונת מאוד: עולמות קרובים אינם בהכרח החמים ביותר, גודל אינו מעיד על מרחק, ותמונה לבדה אינה יכולה להמחיש את הפרשי הקנה המידה. שילוב בין תמונות, טבלה וגרפים מאפשר להבין את המערכת בצורה טובה יותר.

    **מקורות:** [NASA — Solar System Facts](https://science.nasa.gov/solar-system/solar-system-facts/) · [NASA — Planetary Fact Sheet](https://nssdc.gsfc.nasa.gov/planetary/factsheet/index.html) · [NASA/JPL — Solar System Montage](https://science.nasa.gov/photojournal/solar-system-montage-updated/). הנתונים מוצגים בקירוב לפי טבלת NASA המעודכנת ב־13 בנובמבר 2026.
    """#

    static let editorialWater = #"""
    # כמה מים יש בכדור הארץ — וכמה מהם זמינים לנו?

    כשמביטים בכדור הארץ מהחלל, קשה לפספס את הצבע הכחול. אולם הכמות הגדולה של המים אינה אומרת שכולם מתאימים לשתייה. רוב המים נמצאים באוקיינוסים, וחלק גדול מהמים המתוקים מאוחסן בקרח או באדמה.

    ```openui-lang renderTarget=swiftui
    root = Stack([Image("כדור הארץ בתצלום Blue Marble ממשימת אפולו 17","https://science.nasa.gov/wp-content/uploads/2024/03/blue-marble-apollo-17-16x9-1.jpg?w=1024")])
    ```

    *כדור הארץ כפי שצולם במשימת אפולו 17. צילום: NASA.*

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Card([Stack([BoldText("number","71%","מפני כדור הארץ מכוסים מים","metric")])]),Card([Stack([BoldText("number","1.386 מיליארד","קמ״ק מים בכדור הארץ, בקירוב","metric")])])],"row","s","stretch","start",true),Stack([Card([Stack([BoldText("number","96.5%","מהמים נמצאים באוקיינוסים","metric")])]),Card([Stack([BoldText("number","2.5%","מכלל המים הם מים מתוקים, בקירוב","metric")])])],"row","s","stretch","start",true)])
    ```

    ## 1. מים מלוחים לעומת מים מתוקים

    ```openui-lang renderTarget=swiftui
    root = Stack([PieChart(["אוקיינוסים","מים מלוחים אחרים","מים מתוקים"],[96.5,0.9,2.5],"donut")])
    ```

    התרשים מחלק את כלל המים לפי מקורם. בגלל עיגול הנתונים הסכום הוא 99.9%, ולא בדיוק 100%. רוב המים המתוקים אינם נמצאים במאגרים שאפשר לשאוב מהם באופן ישיר.

    ## 2. היכן נמצאים המים המתוקים?

    ```openui-lang renderTarget=swiftui
    root = Stack([PieChart(["קרחונים וכיפות קרח","מי תהום מתוקים","יתר המים המתוקים"],[68.7,30.1,1.2],"donut")])
    ```

    כ־69 מכל 100 יחידות של מים מתוקים קפואות; כ־30 יחידות נמצאות מתחת לקרקע. היתרה הקטנה כוללת אגמים, נהרות, לחות קרקע ומים במקומות נוספים.

    ### נפח מקורות נבחרים

    ```openui-lang renderTarget=swiftui
    root = Stack([Table([Col("מקור",["קרחונים וכיפות קרח","מי תהום מתוקים","אגמים מתוקים","נהרות"]),Col("נפח בקמ״ק",[24064000,10530000,91000,2120],"number"),Col("אחוז מהמים המתוקים",[68.7,30.1,0.26,0.006],"number")])])
    ```

    נהרות מחזיקים רק חלק זעיר מכמות המים הכוללת ברגע נתון. הם עדיין חשובים מאוד לאספקת מים, משום שמים זורמים בהם ומתחדשים במסגרת מחזור המים. מלאי מים ונפח מים הזמינים לשימוש במהלך שנה אינם אותו דבר.

    ## 3. מחזור המים מחבר בין המאגרים

    ```openui-lang renderTarget=swiftui
    root = Stack([Steps([StepsItem("אידוי","חום השמש הופך מים נוזליים לאדי מים."),StepsItem("התעבות","אדי המים מתקררים ונוצרות טיפות בעננים."),StepsItem("משקעים","מים חוזרים לקרקע כגשם או שלג."),StepsItem("זרימה וחלחול","מים מגיעים לנהרות, אגמים ומי תהום ומשם חוזרים למחזור.")])])
    ```

    ## 4. מה פירוש המספרים בחיי היום־יום?

    זמינות של מים נקיים תלויה לא רק בכמות הגלובלית אלא גם במקום, באיכות המים, בתשתיות ובקצב ההתחדשות. אזור עשיר בגשמים עלול לסבול ממחסור אם אין בו תשתית אגירה וטיפול; אזור יבש עשוי להשתמש במי תהום, בהתפלה ובמיחזור מים.

    **בשורה התחתונה:** השפע הכחול שרואים מן החלל אינו מאגר בלתי מוגבל של מי שתייה. חשוב להבחין בין כלל המים, המים המתוקים והמים הזמינים לשימוש.

    מקורות: [USGS — How Much Water is There on Earth?](https://www.usgs.gov/water-science-school/science/how-much-water-there-earth) · [USGS — The distribution of water](https://www.usgs.gov/media/images/distribution-water-and-above-earth) · [NASA — The Water Cycle](https://science.nasa.gov/earth/earth-observatory/the-water-cycle/). האחוזים הם אומדנים מעוגלים.
    """#

    static let editorialApollo = #"""
    # איך אפולו 11 הגיע לירח וחזר לכדור הארץ?

    ביולי 1969, שלושה אסטרונאוטים המריאו מכדור הארץ במשימה שהצליחה להנחית שני בני אדם על הירח ולהחזיר את שלושתם בשלום. המפתח למשימה היה חלוקת החללית למודולים: אחד נשאר במסלול סביב הירח, ואחר ירד לפני השטח ועלה בחזרה.

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Card([Stack([BoldText("number","16 ביולי 1969","יום השיגור","metric")])]),Card([Stack([BoldText("number","20 ביולי 1969","נחיתה על הירח","metric")])])],"row","s","stretch","start",true),Stack([Card([Stack([BoldText("number","8 ימים ו־3 שעות","משך המשימה בקירוב","metric")])]),Card([Stack([BoldText("number","21.6 שעות","משך השהייה על פני הירח","metric")])])],"row","s","stretch","start",true)])
    ```

    ## 1. שלושה אנשים, שלושה תפקידים

    ```openui-lang renderTarget=swiftui
    root = Stack([TextContent("**ניל ארמסטרונג** — מפקד המשימה"),TextContent("פיקד על הצוות ועל הנחיתה, וירד ראשון לפני הירח."),Separator(),TextContent("**באז אולדרין** — טייס רכב הנחיתה"),TextContent("ירד עם ארמסטרונג לפני השטח והשתתף בניסויים ובאיסוף דגימות."),Separator(),TextContent("**מייקל קולינס** — טייס תא הפיקוד"),TextContent("נשאר במסלול סביב הירח, ולאחר מכן קלט את שני חבריו במסלול.")])
    ```

    קולינס נשאר בחללית Columbia. כך לא היה צורך להנחית ולהמריא מחדש עם כל החללית הכבדה. רכב הנחיתה Eagle נשא רק את הצוות ואת הציוד הדרוש לשלב הירחי.

    ## 2. מסלול המשימה, שלב אחר שלב

    ```openui-lang renderTarget=swiftui
    root = Stack([Steps([StepsItem("16 ביולי · שיגור","טיל Saturn V שיגר את החללית למסלול סביב כדור הארץ, ומשם לכיוון הירח."),StepsItem("19 ביולי · מסלול ירחי","החללית נכנסה למסלול סביב הירח."),StepsItem("20 ביולי · נחיתה","Eagle נפרדה ונחתה בים השלווה."),StepsItem("21 ביולי · פעילות על פני השטח","האסטרונאוטים יצאו, ערכו ניסויים ואספו חומר מן הירח. התאריך לפי UTC."),StepsItem("21–22 ביולי · חזרה למסלול","חלקו העליון של Eagle המריא, התחבר ל-Columbia והצוות יצא לכיוון כדור הארץ."),StepsItem("24 ביולי · חזרה לכדור הארץ","תא הפיקוד נחת באוקיינוס השקט.")])])
    ```

    הנחיתה הייתה רק אמצע המשימה. כדי להשלים אותה נדרש גם שיגור מהירח, מפגש בין החלליות במסלול וחזרה בטוחה דרך האטמוספירה.

    ## 3. כמה זמן נמשכו השלבים?

    ```openui-lang renderTarget=swiftui
    root = Stack([Table([Col("פעילות",["כל המשימה","שהייה במסלול סביב הירח","שהייה על פני הירח","פעילות מחוץ לרכב הנחיתה"]),Col("משך בשעות, בקירוב",[195.3,59.5,21.6,2.5],"number")])])
    ```

    ```openui-lang renderTarget=swiftui
    root = Stack([HorizontalBarChart(["כל המשימה","מסלול ירחי","על פני הירח","מחוץ לרכב"],[Series("שעות",[195.3,59.5,21.6,2.5])],"grouped",null,"שעות")])
    ```

    הערכים מתארים משכי זמן נבחרים. חלק מהשלבים מוכלים זה בזה, ולכן אין לחבר את העמודות כדי לחשב את משך המשימה.

    ## 4. מה נשאר מן המשימה המדעית?

    ```openui-lang renderTarget=swiftui
    root = Stack([Stack([Card([Stack([BoldText("number","כ־20 ק״ג","דגימות חומר שהוחזרו לכדור הארץ","metric")])]),Card([Stack([BoldText("number","2.5 שעות","פעילות מחוץ לרכב הנחיתה בקירוב","metric")])])],"row","s","stretch","start",true)])
    ```

    לצד החזרת הדגימות הונחו מכשירים לניסויים מדעיים, ונאספו תצלומים. הדגימות מאפשרות לחוקרים לבחון את הסלעים ואת התהליכים שעיצבו את הירח. הישג המשימה היה אפוא לא רק הנחיתה עצמה, אלא גם החזרה בשלום של בני האדם, הנתונים והחומר המדעי.

    מקורות: [NASA — Apollo 11 Mission Overview](https://www.nasa.gov/missions/apollo/apollo-11/apollo-11-mission-overview/) · [NASA — Record of Lunar Events](https://www.nasa.gov/wp-content/uploads/static/history/ap11ann/ap11events.html) · [Apollo Lunar Surface Journal](https://www.nasa.gov/wp-content/uploads/static/history/alsj/a11/a11ov.html).
    """#

}
