import Foundation

public enum SkillL10n {
    private static let zhTranslations: [String: String] = [
        "Saved Skill settings changed in another window. Reload before trying again.": "保存的技能设置已在其他窗口中更改。请重新加载后再试。",
        "Saved Skill settings could not be read. Skills remain unavailable until the original settings can be read.": "无法读取已保存的技能设置。在能够读取原始设置之前，技能将保持不可用。",
        "Skill changes could not be recovered. Original files have been preserved. Restore access and reload.": "无法恢复技能更改。原始文件已保留。请恢复访问权限后重新加载。",
        "Reload saved settings": "重新加载已保存的设置",
        "Skill requirements": "技能要求",
        "Available": "可用",
        "Unavailable": "不可用",
        "Check compatibility": "检查兼容性",
        "Start engine and recheck": "启动引擎并重新检查",
        "This Skill does not allow manual invocation.": "此技能不允许手动调用。",
        "This Skill is hidden from automatic model invocation.": "此技能不允许模型自动调用。",
        "Suggested installation": "建议安装",
        "Installer suggestions do not install anything automatically. Use a package manager available for the selected runtime.": "安装建议不会自动安装任何内容。请使用所选运行时可用的包管理器。",
        "Skill Center": "技能中心",
        "Model instructions": "模型指令",
        "Skills": "技能",
        "All": "全部",
        "Custom": "自定义",
        "System": "系统",
        "Overrides": "已修改",
        "Search skills...": "搜索技能...",
        "No skills found": "未找到技能",
        "Custom & Imported Skills": "自定义与导入技能",
        "System & Mini App Skills": "系统与小程序技能",
        "Import": "导入",
        "Create Skill": "创建技能",
        "Edit Skill": "编辑技能",
        "Skill Details": "技能详情",
        "Identifier": "标识符",
        "Source": "来源",
        "Enabled": "已启用",
        "Disabled": "已禁用",
        "Instructions": "说明指令",
        "Preferred Tools": "优先工具",
        "Resources": "资源文件",
        "No resources": "无资源文件",
        "Customize (Override)": "自定义覆盖",
        "Reset to Default": "恢复默认",
        "Delete": "删除",
        "Delete Skill": "删除技能",
        "Are you sure you want to delete this skill?": "确定要删除此技能吗？",
        "Cancel": "取消",
        "Save": "保存",
        "Import Skill": "导入技能",
        "Import ZIP Archive": "导入 ZIP 压缩包",
        "Import File": "导入文件",
        "Select ZIP or SKILL.md": "选择 ZIP 或 SKILL.md",
        "Select a ZIP package or a SKILL.md file. Previewing does not run scripts.": "选择 ZIP 包或 SKILL.md 文件。预览不会运行脚本。",
        "Select ZIP File": "选择 ZIP 文件",
        "Install from HTTPS URL": "从 HTTPS 地址安装",
        "Skill Archive URL": "技能压缩包链接",
        "Download & Install": "下载并安装",
        "Installing...": "正在安装...",
        "Success": "成功",
        "Error": "错误",
        "Skill ID": "技能 ID",
        "Title": "名称",
        "Description": "描述",
        "Body / Instructions": "主体说明",
        "Keywords (comma-separated)": "关键词（逗号分隔）",
        "Trigger Hints (comma-separated)": "触发提示（逗号分隔）",
        "Preferred Tool Aliases (comma-separated)": "优先工具别名（逗号分隔）",
        "Preview Resource": "预览资源",
        "Close": "关闭",
        "Compatibility": "兼容性",
        "Compatibility unknown": "兼容性未知",
        "Status": "状态",
        "Unknown": "未知",
        "Last tested": "上次测试",
        "Not recorded": "未记录",
        "Installing or enabling a skill does not verify that its actions can run.": "安装或启用技能并不表示其操作已经过运行验证。"
    ]

    private static let heTranslations: [String: String] = [
        "Saved Skill settings changed in another window. Reload before trying again.": "הגדרות ה-Skills השתנו בחלון אחר. יש לטעון אותן מחדש לפני ניסיון נוסף.",
        "Saved Skill settings could not be read. Skills remain unavailable until the original settings can be read.": "לא ניתן לקרוא את הגדרות ה-Skills השמורות. ה-Skills לא יהיו זמינים עד שניתן יהיה לקרוא את ההגדרות המקוריות.",
        "Skill changes could not be recovered. Original files have been preserved. Restore access and reload.": "לא ניתן לשחזר את השינויים ב-Skills. הקבצים המקוריים נשמרו. יש לשחזר את הגישה ולטעון מחדש.",
        "Reload saved settings": "טעינת ההגדרות השמורות מחדש",
        "Model instructions": "הנחיות למודל",
        "Skills": "מיומנויות",
        "All": "הכול",
        "Custom": "מותאמות אישית",
        "System": "מערכת",
        "Overrides": "התאמות",
        "Search skills...": "חיפוש מיומנויות…",
        "No skills found": "לא נמצאו מיומנויות",
        "Custom & Imported Skills": "מיומנויות אישיות ומיובאות",
        "System & Mini App Skills": "מיומנויות מערכת ומיני־אפליקציות",
        "Import": "ייבוא",
        "Skill Details": "פרטי המיומנות",
        "Source": "מקור",
        "Enabled": "פעיל",
        "Disabled": "כבוי",
        "Preferred Tools": "כלים מועדפים",
        "Resources": "משאבים",
        "No resources": "אין משאבים",
        "Reset to Default": "שחזור ברירת המחדל",
        "Delete": "מחיקה",
        "Delete Skill": "מחיקת המיומנות",
        "Are you sure you want to delete this skill?": "למחוק את המיומנות הזו?",
        "Import Skill": "ייבוא מיומנות",
        "Import ZIP Archive": "ייבוא קובץ ZIP",
        "Select ZIP File": "בחירת קובץ ZIP",
        "Install from HTTPS URL": "התקנה מכתובת HTTPS",
        "Skill Archive URL": "כתובת חבילת המיומנות",
        "Download & Install": "הורדה והתקנה",
        "Installing...": "מתבצעת התקנה…",
        "Success": "הפעולה הצליחה",
        "Error": "שגיאה",
        "Skill ID": "מזהה המיומנות",
        "Body / Instructions": "תוכן והנחיות",
        "Preferred Tool Aliases (comma-separated)": "כינויים לכלים מועדפים, מופרדים בפסיקים",
        "Preview Resource": "תצוגה מקדימה",
        "Close": "סגירה",
        "Skill Center": "מרכז מיומנויות",
        "Skill requirements": "דרישות ה־Skill",
        "Available": "זמין",
        "Unavailable": "לא זמין",
        "Check compatibility": "בדיקת תאימות",
        "Start engine and recheck": "הפעלת מנוע ובדיקה מחדש",
        "This Skill does not allow manual invocation.": "ה־Skill הזה אינו מאפשר הפעלה ידנית.",
        "This Skill is hidden from automatic model invocation.": "ה־Skill הזה מוסתר מהפעלה אוטומטית של המודל.",
        "Suggested installation": "התקנה מוצעת",
        "Installer suggestions do not install anything automatically. Use a package manager available for the selected runtime.": "הצעות ההתקנה אינן מתקינות דבר אוטומטית. יש להשתמש במנהל חבילות הזמין במנוע שנבחר.",
        "Import File": "ייבוא קובץ",
        "Select ZIP or SKILL.md": "בחירת ZIP או SKILL.md",
        "Select a ZIP package or a SKILL.md file. Previewing does not run scripts.": "יש לבחור חבילת ZIP או קובץ SKILL.md. תצוגה מקדימה אינה מריצה סקריפטים.",
        "Compatibility": "תאימות",
        "Compatibility unknown": "תאימות לא ידועה",
        "Status": "מצב",
        "Unknown": "לא ידוע",
        "Last tested": "בדיקה אחרונה",
        "Not recorded": "לא תועד",
        "Installing or enabling a skill does not verify that its actions can run.": "התקנה או הפעלה אינן מאמתות שניתן להריץ את פעולות ה־Skill."
    ]

    // Only the original editor's labels and validation messages use the canonical
    // resource table. Existing Chinese overrides and other Skill lookups stay intact.
    private static let editorCatalogKeys: Set<String> = [
        "Identifier",
        "Title",
        "Description",
        "Instructions",
        "Preferred Canonical Tools",
        "Cancel",
        "Save",
        "Create Skill",
        "Edit Skill",
        "Customize (Override)",
        "Trigger Hints (comma-separated)",
        "Keywords (comma-separated)",
        "Tool Aliases (comma-separated)",
        "No canonical tools registered.",
        "Identifier is required.",
        "Invalid Skill ID: use lowercase letters, numbers, hyphens, and underscores.",
        "Skill '%@' already exists. Edit or override it instead.",
        "Title is required.",
        "Unknown canonical tool(s): %@. Please select or enter valid canonical tools.",
        "Invalid Skill ID '%@'. Use lowercase alphanumeric, dashes or underscores.",
        "Title cannot be empty."
    ]

    public static func string(_ key: String) -> String {
        if (Locale.preferredLanguages.first ?? "").hasPrefix("he"), let he = heTranslations[key] {
            return he
        }
        let isZh = (Locale.preferredLanguages.first ?? "").hasPrefix("zh")
        if isZh, let zh = zhTranslations[key] {
            return zh
        }
        let tableName = editorCatalogKeys.contains(key) ? "Localizable" : "SkillLocalizable"
        return NSLocalizedString(key, tableName: tableName, bundle: HanlinLocalization.bundle, value: key, comment: "")
    }

    public static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: string(key), locale: .current, arguments: arguments)
    }
}

/// Presentation copy only. Model instructions and persisted identifiers stay unchanged.
public enum ComposerTemplateCopy {
    public static func text(_ key: String, fallback: String? = nil, language: String? = nil) -> String {
        let resources = HanlinLocalization.bundle
        let language = language ?? resources.preferredLocalizations.first ?? "en"
        let code = language.hasPrefix("he") ? "he" : language.hasPrefix("zh") ? "zh-Hans" : "en"
        let bundle = resources.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? resources
        return bundle.localizedString(forKey: key, value: fallback ?? key, table: "ComposerTemplates")
    }
}
