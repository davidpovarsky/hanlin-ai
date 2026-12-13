import Foundation
import HanlinPresentationKit

struct LabSourceSheet: Identifiable {
    let id = UUID()
    let sources: [HanlinSourceReference]
}

enum LabRichFixtureError: Error { case externalActionDisabled }

/// Local example payloads through the original native interpreters, not alternate renderers.
enum LabRichFixtures {
    static let openUIAnswer = """
    Native OpenUI tabs rendered inside the original assistant message.

    ```openui-lang renderTarget=swiftui
    $first = "First א🌱"
    $second = "Second ב🌿"
    first = TabItem("first", "First", [TextContent($first)])
    second = TabItem("second", "Second", [TextContent($second)])
    root = Tabs([first, second])
    ```

    Select either tab. No service or tool is called.
    """
    // Offline sample conversations, using only the original native catalog.
    static let businessDashboard = """
    הנה סקירת ביצועים לחצי השנה הראשונה. הנתונים להמחשה בלבד, באלפי שקלים.

    ```openui-lang renderTarget=swiftui
    revenue = Card([CardHeader("הכנסות"),BoldText("number","₪ 483,000","+12% מול היעד","metric")])
    expenses = Card([CardHeader("הוצאות"),BoldText("number","₪ 331,000","68.5% מהמחזור")])
    profit = Card([CardHeader("רווח תפעולי"),BoldText("number","₪ 152,000","31.5% מהמחזור")])
    kpis = Stack([revenue,expenses,profit],"row","s","stretch","start",true)
    months = ["ינו׳","פבר׳","מרץ","אפר׳","מאי","יוני"]
    income = [65,70,75,82,91,100]
    costs = [48,50,53,56,60,64]
    trend = LineChart(months,[Series("הכנסות",income),Series("הוצאות",costs)],"linear",null,"אלפי ₪",240)
    bars = BarChart(months,[Series("רווח",[17,20,22,26,31,36])],"grouped")
    mix = PieChart(["מוצרים","שירותים","מנויים"],[210,153,120],"donut")
    rows = Table([Col("חודש",months),Col("הכנסות",income,"number"),Col("הוצאות",costs,"number"),Col("רווח",[17,20,22,26,31,36],"number")])
    tabs = Tabs([TabItem("trend","מגמות",[trend,bars]),TabItem("mix","פילוח",[mix]),TabItem("rows","נתונים",[rows])])
    root = Stack([kpis,Card([CardHeader("סקירת חצי שנה","בחר תצוגה"),tabs])])
    ```

    ## מסקנות ופעולות

    הרווח החודשי עולה מ-17 אלף ₪ ל-36 אלף ₪. אפשר לעבור בין הגרפים לטבלת הנתונים.

    ```openui-lang renderTarget=swiftui
    a = AccordionItem("growth","מנועי הצמיחה",[TextContent("ההכנסות משירותים ומנויים תומכות בתזרים חוזר. יוני הוא החודש החזק ביותר בדוגמה.")])
    b = AccordionItem("risk","עלויות וסיכונים",[TextContent("יש לבדוק את עלות רכישת הלקוחות ואת ההוצאות הקבועות.")])
    c = AccordionItem("next","המשך עבודה",[TextContent("הגדירו יעדים לרבעון הבא ובדקו רווחיות לפי ערוץ.")])
    action = Button("הכן תוכנית לרבעון הבא",@ToAssistant("בנה תוכנית עבודה לפי נתוני הדוגמה של העסק."))
    root = Card([CardHeader("ניתוח והמלצות"),TextCallout("info","מדד למעקב","עלות רכישת לקוח מול הכנסה חוזרת"),Accordion([a,b,c]),Buttons([action])])
    ```
    """

    static let tripPlanner = """
    ## חופשה משפחתית בת 7 ימים
    מסלול דוגמה לצפון איטליה למשפחה של ארבעה. המחירים להמחשה בלבד, ללא בדיקת זמינות או הזמנה.

    ```openui-lang renderTarget=swiftui
    summary = EntityList([{left:"משך",right:"7 ימים"},{left:"מטיילים",right:"4"},{left:"תקציב לדוגמה",right:"€2,450"},{left:"בסיסים",right:"מילאנו • גארדה • ורונה"}])
    schedule = Table([Col("יום",["1","2","3","4","5","6","7"]),Col("אזור",["מילאנו","מילאנו","גארדה","גארדה","סירמיונה","ורונה","מילאנו"]),Col("תוכנית",["הגעה","מרכז העיר","התמקמות","אגם","טיול משפחתי","העיר העתיקה","חזרה"])])
    costs = PieChart(["לינה","תחבורה","אוכל","פעילויות","אחר"],[980,440,560,320,150],"donut")
    days = BarChart(["1","2","3","4","5","6","7"],[Series("הוצאה יומית",[380,300,410,310,300,400,350])],"grouped",null,"€",220)
    detail = Accordion([AccordionItem("city","ימים 1–2 · מילאנו",[TextContent("יום הגעה רגוע, פארק, מרכז העיר ומוזיאון לבחירה.")]),AccordionItem("lake","ימים 3–5 · גארדה",[TextContent("בסיס אחד ליד האגם וטיולי יום קצרים.")]),AccordionItem("verona","ימים 6–7 · ורונה",[TextContent("העיר העתיקה וחזרה לנמל התעופה.")])])
    root = Stack([Card([CardHeader("תוכנית הטיול"),summary,Tabs([TabItem("route","מסלול",[schedule]),TabItem("budget","תקציב",[costs,days])])]),Card([CardHeader("יום אחר יום"),detail])])
    ```

    ## התאמה אישית
    ```openui-lang renderTarget=swiftui
    pace = RadioGroup("pace",[RadioItem("רגוע","מעט נסיעות","slow"),RadioItem("מאוזן","פעילות אחת או שתיים ביום","balanced"),RadioItem("פעיל","יותר יעדים","active")],"balanced")
    interests = CheckBoxGroup("interests",[CheckBoxItem("טבע","אגמים ופארקים","nature",true),CheckBoxItem("תרבות","מוזיאונים וערים","culture",false),CheckBoxItem("אוכל","שווקים ואוכל מקומי","food",true)])
    stay = Select("stay",[SelectItem("hotel","מלון"),SelectItem("apartment","דירה"),SelectItem("farm","אירוח כפרי")],"בחר סוג לינה")
    f1 = FormControl("קצב הטיול",pace)
    f2 = FormControl("העדפות",interests)
    f3 = FormControl("לינה",stay)
    next = Button("התאם את המסלול",@ToAssistant("התאם את מסלול הדוגמה לפי העדפות הטופס."))
    root = Card([CardHeader("בחר את החופשה שלך"),Form("tripPreferences",Buttons([next]),[f1,f2,f3])])
    ```
    """

    static let productComparison = """
    ## Compare three design workstations
    Fictional configurations for a design studio, not current retail offers. Scores are illustrative.

    ```openui-lang renderTarget=swiftui
    a = Card([CardHeader("Studio A","Portable"),BoldText("number","$1,299"),TagBlock(["16 GB","512 GB","1.2 kg"]),TextContent("Best for travel and light illustration.")])
    b = Card([CardHeader("Studio B","Balanced"),BoldText("number","$1,899"),TagBlock(["32 GB","1 TB","1.6 kg"]),TextContent("Extra memory for large layouts.")])
    c = Card([CardHeader("Studio C","Performance"),BoldText("number","$2,699"),TagBlock(["64 GB","2 TB","2.1 kg"]),TextContent("More headroom for demanding workloads.")])
    factors = ["Speed","Memory","Portability","Display","Value"]
    radar = RadarChart(factors,[Series("Studio A",[6,5,10,7,9]),Series("Studio B",[8,8,8,9,8]),Series("Studio C",[10,10,5,9,6])])
    scores = HorizontalBarChart(["Studio A","Studio B","Studio C"],[Series("Overall",[7.4,8.2,8.0])],"grouped")
    specs = Table([Col("Specification",["Price","RAM","SSD","Weight","Display","Battery estimate"]),Col("Studio A",["$1,299","16 GB","512 GB","1.2 kg","13 inch","12 h"]),Col("Studio B",["$1,899","32 GB","1 TB","1.6 kg","14 inch","10 h"]),Col("Studio C",["$2,699","64 GB","2 TB","2.1 kg","16 inch","8 h"])])
    root = Stack([Stack([a,b,c],"row","s","stretch","start",true),Card([CardHeader("Compare configurations"),Tabs([TabItem("radar","Radar",[radar]),TabItem("rank","Scores",[scores]),TabItem("spec","Specifications",[specs])])])])
    ```

    ### Which matters most?
    ```openui-lang renderTarget=swiftui
    priority = OptionCards("priority","single",[OptionCard("travel","Portability","Carry it every day"),OptionCard("speed","Performance","Large projects"),OptionCard("price","Budget","Keep costs low")],{required:true},"speed")
    notes = TextArea("notes","Tell us about your workload",3)
    p1 = FormControl("Primary priority",priority)
    p2 = FormControl("Additional requirements",notes)
    submit = Button("Refine comparison",@ToAssistant("Refine the fictional workstation comparison using my selected preferences."))
    root = Card([CardHeader("Tailor the recommendation"),Form("workstationPreferences",Buttons([submit]),[p1,p2])])
    ```
    """

    static let eventBudget = """
    ## מחשבון תקציב לאירוע
    65 ₪ לאורח, 1,200 ₪ הוצאות קבועות ותוספות לבחירה. הזז את הסליידר כדי לעדכן את החישוב.

    ```openui-lang renderTarget=swiftui
    $guests = [80]
    $extras = [500]
    guests = Slider("guests","continuous",20,200,5,[80],"מספר משתתפים",null,$guests)
    extras = Slider("extras","continuous",0,2000,100,[500],"תוספות בשקלים",null,$extras)
    g = FormControl("מספר משתתפים",guests)
    e = FormControl("תוספות",extras)
    next = Button("הכן הצעת מחיר לדוגמה",@ToAssistant("הכן הצעת מחיר לדוגמה לפי הבחירות שלי."))
    total = $guests[0] * 65 + 1200 + $extras[0]
    breakdown = PieChart(["אורחים","קבוע","תוספות"],[$guests[0] * 65,1200,$extras[0]],"donut")
    metrics = EntityList([{left:"משתתפים",right:"" + $guests[0]},{left:"עלות משתנה",right:"₪ " + ($guests[0] * 65)},{left:"הוצאות קבועות",right:"₪ 1200"},{left:"תוספות",right:"₪ " + $extras[0]}])
    root = Stack([Card([CardHeader("הגדרות האירוע"),Form("eventBudget",Buttons([next]),[g,e])]),Card([CardHeader("סה״כ תקציב"),BoldText("number","₪ " + total),breakdown,metrics])])
    ```

    ### תרחישי השוואה
    ```openui-lang renderTarget=swiftui
    base = Table([Col("אורחים",[40,60,80,100,150],"number"),Col("עלות משתנה",[2600,3900,5200,6500,9750],"number"),Col("סה״כ",[4300,5600,6900,8200,11450],"number")])
    chart = LineChart(["40","60","80","100","150"],[Series("סה״כ ₪",[4300,5600,6900,8200,11450])],"linear")
    root = Card([CardHeader("תרחישי תקציב","תוספת קבועה של 500 ₪"),chart,base])
    ```
    """

    static let projectReport = """
    ## דוח פיתוח מקיף — נתוני הדגמה
    מעקב אחר צוות פיקטיבי לאורך ארבעה שבועות. לא מדובר בנתוני הפרויקט האמיתיים.

    ```openui-lang renderTarget=swiftui
    progress = Card([CardHeader("סיכום משימות"),BoldText("number","78 / 100","משימות שהושלמו"),PieChart(["הושלם","בביצוע","טרם התחיל"],[78,15,7],"donut")])
    velocity = AreaChart(["W1","W2","W3","W4"],[Series("משימות שהושלמו",[12,30,52,78])],"linear")
    scatter = ScatterChart([ScatterSeries("הרצות",[Point(1,42),Point(2,38),Point(3,31),Point(4,29),Point(5,24),Point(6,21),Point(7,18),Point(8,19)])],"הרצה","זמן בשניות")
    rows = Table([Col("רכיב",["SDK","UI","Rendering","Tools","Sync","Storage","Tests","Release","Docs","Security","Localization","Accessibility"]),Col("הושלם",[9,8,7,7,6,8,10,3,4,6,5,5],"number"),Col("נותר",[1,2,3,3,1,0,0,3,2,2,3,2],"number")])
    root = Stack([progress,Card([CardHeader("מגמות ויציבות"),Tabs([TabItem("velocity","קצב",[velocity]),TabItem("duration","הרצות",[scatter]),TabItem("tasks","משימות",[rows])])])])
    ```

    ## תוכנית לשבוע הבא
    ```openui-lang renderTarget=swiftui
    steps = Steps([StepsItem("אימות מקור","בדיקת גרסאות ותלויות"),StepsItem("בדיקות קבלה","הרצות נייטיביות"),StepsItem("בדיקות ממשק","RTL, LTR וגדלים שונים"),StepsItem("מסירה","בנייה ותיעוד")])
    risks = ListBlock([ListItem("עומס זיכרון","בדוק גלילה בשיחה ארוכה"),ListItem("תלויות","אמת את הגרסאות הנעולות"),ListItem("ממשק","בדיקה במכשיר אמיתי")],"number")
    root = Stack([Card([CardHeader("שלבי מסירה"),steps]),Card([CardHeader("נקודות לבדיקה"),risks,TextCallout("warning","ראיות קבלה","אין לסמן משימה כמושלמת לפני בדיקה.")])])
    ```

    ```openui-lang renderTarget=swiftui
    checks = CheckBoxGroup("releaseChecks",[CheckBoxItem("בדיקות יחידה","רכיבי ליבה","unit",true),CheckBoxItem("בדיקות ממשק","התנהגות בפועל","ui",false),CheckBoxItem("מכשיר פיזי","קבלה חזותית","device",false)])
    owners = Select("owner",[SelectItem("sdk","SDK"),SelectItem("ui","UI"),SelectItem("qa","QA")],"בחר אחראי")
    f1 = FormControl("בדיקות נדרשות",checks)
    f2 = FormControl("אחראי",owners)
    submit = Button("הכן תוכנית בדיקות",@ToAssistant("הכן תוכנית בדיקות מקומית לפי הבחירות."))
    root = Card([CardHeader("הגדרת המשך עבודה"),Form("releasePlan",Buttons([submit]),[f1,f2])])
    ```
    """

    static let studyGuide = """
    # מדריך לימוד · Study guide
    תרחיש דו-לשוני להבנת מבנה טיעון לוגי, עם שאלת תרגול.

    ```openui-lang renderTarget=swiftui
    concepts = Table([Col("מונח",["הנחה","טענה","ראיה","קושיה","מסקנה"]),Col("English",["Premise","Claim","Evidence","Objection","Conclusion"]),Col("תפקיד",["נקודת מוצא","מה רוצים להוכיח","תמיכה בטענה","בדיקת חולשה","תוצאה"])])
    examples = Accordion([AccordionItem("one","דוגמה א׳ — טענה",[TextContent("אם כל א׳ הוא ב׳ וכל ב׳ הוא ג׳, ניתן להסיק שכל א׳ הוא ג׳.")]),AccordionItem("two","דוגמה ב׳ — קושיה",[TextContent("מה יקרה אם ההנחה השנייה אינה נכונה?")]),AccordionItem("three","דוגמה ג׳ — יישום",[TextContent("נסח טענה משלך והפרד בין ראיה למסקנה.")])])
    steps = Steps([StepsItem("קריאה","קרא את הטענה"),StepsItem("מיפוי","זהה הנחות ומסקנה"),StepsItem("בדיקה","חפש דוגמה נגדית"),StepsItem("סיכום","נסח במילים שלך")])
    root = Stack([Card([CardHeader("מושגי יסוד"),concepts]),Card([CardHeader("ניתוח מודרך"),examples]),Card([CardHeader("דרך הלימוד"),steps])])
    ```

    ## בחן את עצמך
    ```openui-lang renderTarget=swiftui
    $answer = "premise"
    q1 = RadioGroup("question",[RadioItem("הנחה","נקודת מוצא","premise"),RadioItem("ראיה","התמיכה בטענה","evidence"),RadioItem("מסקנה","התוצאה של ההיסק","conclusion")],"premise",null,$answer)
    feedback = $answer == "conclusion" ? TextCallout("success","נכון","מסקנה היא התוצאה של ההיסק.") : TextContent("בחר את המונח המתאר את תוצאת ההיסק.")
    explanation = TextArea("explanation","כתוב הסבר קצר בעברית או באנגלית",4)
    a = FormControl("מהי התוצאה של ההיסק?",q1)
    b = FormControl("הסבר",explanation)
    submit = Button("הכן שאלות המשך",@ToAssistant("הכן שאלות המשך לתרגול לפי התשובה שלי."))
    root = Card([CardHeader("שאלת תרגול"),Form("studyQuiz",Buttons([submit]),[a,b]),feedback])
    ```
    """

    static let formFrames = [
        #"{"version":"1.0","createSurface":{"surfaceId":"lab-form","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}"#,
        #"{"version":"1.0","updateDataModel":{"surfaceId":"lab-form","path":"/","value":{"name":"שלום"}}}"#,
        #"{"version":"1.0","updateComponents":{"surfaceId":"lab-form","components":[{"id":"root","component":"Card","child":"fields"},{"id":"fields","component":"Column","children":["greeting","name","submit"]},{"id":"greeting","component":"Text","text":{"@path":"/name"}},{"id":"name","component":"TextField","label":"Name","value":{"@path":"/name"}},{"id":"submit","component":"Button","child":"submitLabel","action":{"event":{"name":"submit","context":{"name":{"@path":"/name"}}}}},{"id":"submitLabel","component":"Text","text":"Continue"}]}}"#
    ]
}
