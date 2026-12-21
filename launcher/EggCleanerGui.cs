// EggCleaner.exe - Windows GUI for eggcleaner.
// It carries src\EggCleaner.ps1 and src\EggCleaner.Core.ps1 as embedded
// resources and only calls them: "List" mode to fill the window, "Remove" mode
// with a selection file for the checked rows. No detection or removal logic
// lives here (MAP.md). The manifest asks for administrator rights at start.
//
// Test hooks (no window is shown):
//   EggCleaner.exe --selftest <out.txt>         scan, fill the list, write the rows
//   EggCleaner.exe --selftest-remove <out.txt>  same, then remove the default-checked rows
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

[assembly: AssemblyTitle("eggcleaner (알닦이)")]
[assembly: AssemblyDescription("Finds and removes programs that companies, public institutions and schools must not use without a licence, and installs free ones")]
[assembly: AssemblyProduct("eggcleaner")]
[assembly: AssemblyVersion("0.8.0.0")]
[assembly: AssemblyFileVersion("0.8.0.0")]

// The window's language: Korean (default) or English (the KO / EN switch at the top right).
static class L
{
    public static bool En;
    public static string T(string ko, string en) { return En ? en : ko; }
}

class Row
{
    public string Token;      // P:<product> or K:<registry key path>
    public string Name, Version, Publisher, Class, Method;
    public string Notice = "";   // short note shown in the list; non-empty rows get a notice when checked
    public bool Antivirus;
    public bool OpenOnly;        // ALYac and other ESTsecurity products: the tool only opens their uninstaller
    public string InstallDate = "", DateFrom = "", State = "", Use = "-";
    public bool Checkable, DefaultChecked;
    // Alternatives (installed after removal): the product replaced, what for, size, host, a note.
    public bool IsAlt;
    public string AltFor = "", Purpose = "", Host = "", Note = "", Guide = "";
    public string Advice = "";   // the 안내 column: what to do with it and why (programs cleaned up together)
    public int SizeMB;
    // Programs to review (not ESTsoft): use and advice per audience (0 회사, 1 공공기관, 2 학교), and the source.
    public bool IsExtra;
    public string[] UseBy = new string[] { "", "", "" }, AdviceBy = new string[] { "", "", "" };
    public string Source = "", Vendor = "", Checked = "";
    public bool Quiet;            // removed silently with switches tried in the sandbox
    public string Group = "";     // GOM (GOM programs) or Ad (ad programs GOM installers add: checked at start)
    // Codes behind the shown text (the shown text follows the language; logic reads only these).
    public string Cls = "";       // Target, Protected, Extra, Unlisted, Suspect, Leftover, Shared, Alt
    public string StateCode = "", UseCode = "", InstalledVersion = "";
    public bool CanUninstall, FreeForBusiness;
    public int LeftCount;
    public string NameKo = "", NameEn = "", LabelKo = "", LabelEn = "", VendorEn = "";
    public string PurposeKo = "", PurposeEn = "", NoteKo = "", NoteEn = "";
    public string[] AdviceByEn = new string[] { "", "", "" };
}

class Backend
{
    public string Dir, Script, LogFile;
    // What this window's runs did, in memory only; it reaches a file only through SaveLog.
    readonly List<string> history = new List<string>();
    public void Record(string line) { lock (history) history.Add(line); }
    FileStream lockFile;

    public Backend()
    {
        // Folders left by a run that was killed (its cleanup never ran). A live window keeps
        // its "lock" file open, so its folder cannot be taken from under it.
        try
        {
            List<string> left = new List<string>(Directory.GetDirectories(Path.GetTempPath(), "eggcleaner_*"));
            left.AddRange(Directory.GetDirectories(Path.GetTempPath(), "egg_cleaner_*")); // named so until 0.5.3
            foreach (string old in left)
            {
                if (Directory.GetLastWriteTimeUtc(old) >= DateTime.UtcNow.AddHours(-1)) continue;
                string lk = Path.Combine(old, "lock");
                try { if (File.Exists(lk)) File.Delete(lk); } catch { continue; }
                try { Directory.Delete(old, true); } catch { }
            }
        }
        catch { }
        Dir = Path.Combine(Path.GetTempPath(), "eggcleaner_" + Guid.NewGuid().ToString("N"));
        string src = Path.Combine(Dir, "src");
        Directory.CreateDirectory(src);
        lockFile = new FileStream(Path.Combine(Dir, "lock"), FileMode.Create, FileAccess.ReadWrite, FileShare.None);
        Assembly asm = Assembly.GetExecutingAssembly();
        foreach (string name in new string[] { "EggCleaner.ps1", "EggCleaner.Core.ps1" })
        {
            using (Stream s = asm.GetManifestResourceStream(name))
            {
                if (s == null) throw new InvalidOperationException("missing resource " + name);
                using (FileStream f = File.Create(Path.Combine(src, name))) { s.CopyTo(f); }
            }
        }
        Script = Path.Combine(src, "EggCleaner.ps1");
        LogFile = "";
    }

    static string ExeDir { get { return Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location); } }
    static string Documents { get { return Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments); } }

    // Logs go right beside the exe; Documents when that folder is read-only. The script names them.
    public static string FindLogDir()
    {
        try { using (new FileStream(Path.Combine(ExeDir, "eggcleaner_" + Guid.NewGuid().ToString("N") + ".tmp"), FileMode.CreateNew, FileAccess.Write, FileShare.None, 16, FileOptions.DeleteOnClose)) { } return ExeDir; }
        catch { return Documents; }
    }

    // The Save log button: one new file with everything, put together now. Returns its path.
    public string SaveLog()
    {
        string hist = Path.Combine(Dir, "history.txt");
        string saved = "", last = "";
        try
        {
            lock (history) File.WriteAllLines(hist, history.ToArray(), new UTF8Encoding(false));
            Version v = Assembly.GetExecutingAssembly().GetName().Version;
            List<string> a = new List<string>();
            a.Add("-Mode"); a.Add("Report"); a.Add("-HistoryFile"); a.Add(hist); a.Add("-LogDir"); a.Add(FindLogDir());
            a.Add("-AppVersion"); a.Add(v.Major + "." + v.Minor + "." + Math.Max(0, v.Build));
            a.Add("-Lang"); a.Add(L.En ? "en" : "ko");
            int rc = Run(a, delegate(string line) { lock (hist) { if (line.StartsWith("@@LOGFILE|")) saved = line.Substring(10); else if (line.Trim() != "") last = line.Trim(); } });
            if (rc != 0 || saved == "") throw new InvalidOperationException(last != "" ? last : string.Format(L.T("코드 {0}", "code {0}"), rc));
        }
        finally { try { File.Delete(hist); } catch { } }
        LogFile = saved;
        return saved;
    }

    // The log this window saved last, else the newest one in the folder; "" when there is none.
    public string NewestLog()
    {
        if (LogFile != "" && File.Exists(LogFile)) return LogFile;
        string best = "";
        try
        {
            foreach (string dir in new string[] { ExeDir, Documents })
            foreach (string f in Directory.GetFiles(dir, "eggcleaner-*.log"))
            {
                string n = Path.GetFileName(f);
                if (!System.Text.RegularExpressions.Regex.IsMatch(n, @"^eggcleaner-\d{6}-\d{6}-\d{3}\.log$")) continue;
                if (best == "" || string.CompareOrdinal(n.Substring(0, 24), Path.GetFileName(best).Substring(0, 24)) > 0) best = f;
            }
        }
        catch { }
        return best;
    }

    public void Cleanup()
    {
        try { if (lockFile != null) lockFile.Dispose(); } catch { }
        try { Directory.Delete(Dir, true); } catch { }
    }

    static string PowerShellExe()
    {
        string root = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        string native = Path.Combine(root, @"Sysnative\WindowsPowerShell\v1.0\powershell.exe");
        if (File.Exists(native)) return native;
        return Path.Combine(root, @"System32\WindowsPowerShell\v1.0\powershell.exe");
    }

    // Runs the script hidden; every output line goes to onLine. Returns the exit code.
    public string CancelFile { get { return Path.Combine(Dir, "cancel"); } }
    public void RequestCancel() { try { File.WriteAllText(CancelFile, "stop"); } catch { } }

    // Lines "@@PROGRESS|done|total|text" from the script move the progress bar, not the log.
    public static bool IsProgress(string line, out int done, out int total, out string text)
    {
        done = total = 0; text = "";
        if (line == null || !line.StartsWith("@@PROGRESS|")) return false;
        string[] p = line.Split(new char[] { '|' }, 4);
        if (p.Length < 4) return false;
        int.TryParse(p[1], out done); int.TryParse(p[2], out total); text = p[3];
        return true;
    }

    public int Run(List<string> args, Action<string> onLine)
    {
        List<string> all = new List<string>();
        all.Add("-NoProfile"); all.Add("-NonInteractive"); all.Add("-ExecutionPolicy"); all.Add("Bypass");
        all.Add("-File"); all.Add(Script);
        all.AddRange(args);
        ProcessStartInfo psi = new ProcessStartInfo(PowerShellExe(), JoinArgs(all));
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.RedirectStandardInput = true;
        psi.RedirectStandardOutput = true;
        psi.RedirectStandardError = true;
        psi.StandardOutputEncoding = Encoding.UTF8;
        psi.StandardErrorEncoding = Encoding.UTF8;
        using (Process p = new Process())
        {
            p.StartInfo = psi;
            p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null && onLine != null) onLine(e.Data); };
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null && onLine != null) onLine(e.Data); };
            p.Start();
            p.StandardInput.Close();   // a stray prompt fails instead of hanging
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            p.WaitForExit();
            return p.ExitCode;
        }
    }

    public List<Row> Scan(Action<string> onLine)
    {
        string json = Path.Combine(Dir, "list.json");
        if (File.Exists(json)) File.Delete(json);
        List<string> a = new List<string>();
        a.Add("-Mode"); a.Add("List"); a.Add("-JsonOut"); a.Add(json); a.Add("-Lang"); a.Add(L.En ? "en" : "ko"); if (onLine != null) a.Add("-ShowFind");
        // "@@FIND|text" is a log line, "@@SCAN|step|of|text" moves the bar; anything else is not shown.
        int rc = Run(a, delegate(string line) {
            if (onLine == null) return;
            if (line.StartsWith("@@FIND|")) onLine(line.Substring(7)); else if (line.StartsWith("@@SCAN|")) onLine(line);
        });
        if (rc != 0 || !File.Exists(json)) throw new InvalidOperationException(string.Format(L.T("검색에 실패했습니다 (코드 {0})", "The scan failed (code {0})"), rc));
        return ParseRows(File.ReadAllText(json, Encoding.UTF8));
    }

    public static List<Row> ParseRows(string jsonText)
    {
        JavaScriptSerializer js = new JavaScriptSerializer();
        js.MaxJsonLength = int.MaxValue;
        object parsed = js.DeserializeObject(jsonText);
        List<Dictionary<string, object>> items = new List<Dictionary<string, object>>();
        object[] arr = parsed as object[];
        if (arr != null) foreach (object o in arr) { Dictionary<string, object> d = o as Dictionary<string, object>; if (d != null) items.Add(d); }
        return MakeRows(items);
    }

    static string S(Dictionary<string, object> d, string k)
    {
        object v;
        if (d.TryGetValue(k, out v) && v != null) return Convert.ToString(v);
        return "";
    }

    static string Or(string v, string fallback) { return v != "" ? v : fallback; }

    static List<Row> MakeRows(List<Dictionary<string, object>> items)
    {
        List<Row> rows = new List<Row>();
        Dictionary<string, bool> productHasProgram = new Dictionary<string, bool>();
        Dictionary<string, int> leftovers = new Dictionary<string, int>();
        Dictionary<string, string> labels = new Dictionary<string, string>(), labelsEn = new Dictionary<string, string>();
        Dictionary<string, bool> free = new Dictionary<string, bool>();
        Dictionary<string, string> use = new Dictionary<string, string>();
        int sharedFree = 0;
        foreach (Dictionary<string, object> d in items)
        {
            string kind = S(d, "Kind"), cls = S(d, "Class"), prod = S(d, "Product");
            if (kind == "Process") continue;
            if (kind == "Alternative")
            {
                Row a = new Row();
                a.IsAlt = true; a.Cls = "Alt"; a.Token = "A:" + S(d, "KeyPath"); a.AltFor = prod;
                a.NameKo = S(d, "Name"); a.NameEn = Or(S(d, "NameEn"), a.NameKo);
                a.PurposeKo = S(d, "Purpose"); a.PurposeEn = Or(S(d, "PurposeEn"), a.PurposeKo);
                a.NoteKo = S(d, "Note"); a.NoteEn = Or(S(d, "NoteEn"), a.NoteKo);
                a.Host = S(d, "Host");
                int mb; int.TryParse(S(d, "SizeMB"), out mb); a.SizeMB = mb;
                a.UseCode = S(d, "InstitutionUse");
                string have = S(d, "InstalledVersion");
                a.InstalledVersion = have;
                a.StateCode = S(d, "State") == "Installed" ? "Installed" : "";
                // An installed alternative can still be picked: it is updated when a newer version exists.
                a.Checkable = a.StateCode == "" || have != ""; a.DefaultChecked = false;
                if (S(d, "KeyPath") == "SnipGuide") { a.Checkable = false; a.StateCode = "Guide"; a.Guide = S(d, "Location"); }
                a.Version = ""; a.Publisher = "";
                rows.Add(a);
                continue;
            }
            if (cls == "Target" && prod == "ALToolsShared" && S(d, "SharedFree") == "True") sharedFree++;
            if (cls == "Target" && prod != "" && prod != "ALToolsShared")
            {
                labels[prod] = S(d, "ProductLabel"); labelsEn[prod] = Or(S(d, "ProductLabelEn"), S(d, "ProductLabel"));
                if (S(d, "FreeForBusiness") == "True") free[prod] = true;
                if (S(d, "InstitutionUse") != "") use[prod] = S(d, "InstitutionUse");
                if (kind == "Program") productHasProgram[prod] = true;
                else { int n; leftovers.TryGetValue(prod, out n); leftovers[prod] = n + 1; }
            }
            if (kind != "Program") continue;
            Row r = new Row();
            r.Name = S(d, "Name"); r.Version = S(d, "Version"); r.Publisher = S(d, "Publisher");
            r.CanUninstall = S(d, "CanUninstall") == "True";
            r.FreeForBusiness = S(d, "FreeForBusiness") == "True";
            r.Antivirus = S(d, "Antivirus") == "True";
            r.OpenOnly = S(d, "OpenOnly") == "True";
            r.NoteKo = S(d, "Note"); r.NoteEn = Or(S(d, "NoteEn"), r.NoteKo);
            r.InstallDate = S(d, "InstallDate"); r.DateFrom = S(d, "InstallDateFrom");
            r.StateCode = S(d, "State"); r.UseCode = S(d, "InstitutionUse");
            r.Vendor = S(d, "Vendor"); r.VendorEn = Or(S(d, "VendorEn"), r.Vendor);
            r.Cls = cls == "Target" || cls == "Protected" || cls == "Extra" || cls == "Unlisted" ? cls : "Suspect";
            if (cls == "Extra")
            {
                r.IsExtra = true; r.Source = S(d, "Source"); r.Checked = S(d, "Checked"); r.Quiet = S(d, "Quiet") == "True";
                r.Group = S(d, "Group");
                r.UseBy = new string[] { S(d, "UseCompany"), S(d, "UseGovernment"), S(d, "UseSchool") };
                r.AdviceBy = new string[] { S(d, "AdviceCompany"), S(d, "AdviceGovernment"), S(d, "AdviceSchool") };
                r.AdviceByEn = new string[] { Or(S(d, "AdviceCompanyEn"), r.AdviceBy[0]), Or(S(d, "AdviceGovernmentEn"), r.AdviceBy[1]), Or(S(d, "AdviceSchoolEn"), r.AdviceBy[2]) };
            }
            if (cls == "Target")
            {
                r.Token = "P:" + prod; r.Checkable = true; r.DefaultChecked = true;
            }
            else
            {
                r.Token = "K:" + S(d, "KeyPath"); r.Checkable = r.CanUninstall;
                // Ad programs start checked (the script says which: DefaultChecked).
                r.DefaultChecked = r.IsExtra && r.Checkable && S(d, "DefaultChecked") == "True";
            }
            rows.Add(r);
        }
        foreach (KeyValuePair<string, int> kv in leftovers)
        {
            if (productHasProgram.ContainsKey(kv.Key)) continue;
            Row r = new Row();
            r.Cls = "Leftover"; r.LeftCount = kv.Value;
            r.LabelKo = labels.ContainsKey(kv.Key) && labels[kv.Key] != "" ? labels[kv.Key] : kv.Key;
            r.LabelEn = labelsEn.ContainsKey(kv.Key) && labelsEn[kv.Key] != "" ? labelsEn[kv.Key] : kv.Key;
            r.Token = "P:" + kv.Key; r.Version = ""; r.Publisher = "";
            r.Checkable = true; r.DefaultChecked = true;
            r.FreeForBusiness = free.ContainsKey(kv.Key);
            r.StateCode = "Leftover";
            if (use.ContainsKey(kv.Key)) r.UseCode = use[kv.Key];
            rows.Add(r);
        }
        // Shared ALTools parts left after everything else went (for example once the user
        // finished ALYac's own uninstaller): one row, so they can still be cleaned.
        if (sharedFree > 0)
        {
            Row r = new Row();
            r.Cls = "Shared"; r.LeftCount = sharedFree;
            r.Token = "P:ALToolsShared"; r.Version = ""; r.Publisher = "";
            r.Checkable = true; r.DefaultChecked = true; r.StateCode = "Leftover"; r.UseCode = "Tool";
            rows.Add(r);
        }
        foreach (Row r in rows) Localize(r);
        rows.Sort(delegate(Row x, Row y) {
            int c = Rank(x).CompareTo(Rank(y));
            return c != 0 ? c : string.Compare(x.Name, y.Name, StringComparison.CurrentCulture);
        });
        return rows;
    }

    // Where the PC is used: 0 회사, 1 공공기관, 2 학교 (the setting at the top of the window).
    public static int Audience = 0;
    public static string[] AudienceNames { get { return L.En ? new string[] { "Company", "Public institution", "School" } : new string[] { "회사", "공공기관", "학교" }; } }

    public static void ApplyAudience(Row r) { Localize(r); }

    // The shown text of a row, from its codes, in the window's language and for the audience.
    public static void Localize(Row r)
    {
        if (r.IsAlt)
        {
            r.Name = L.En ? r.NameEn : r.NameKo; r.Purpose = L.En ? r.PurposeEn : r.PurposeKo; r.Note = L.En ? r.NoteEn : r.NoteKo;
            r.Use = UseText(r.UseCode);
            string v = r.InstalledVersion;
            r.State = r.StateCode == "Guide" ? L.T("안내", "Guide")
                    : r.StateCode == "Installed" ? (v != "" && v != "?" ? L.T("설치됨 ", "Installed ") + v : L.T("설치됨", "Installed")) : "";
            r.Class = L.T("대안", "Alternative");
            r.Method = r.StateCode == "Guide" ? L.T("안내", "Guide") : L.T("자동 설치", "Auto install");
            return;
        }
        if (r.Cls == "Leftover") r.Name = (L.En ? r.LabelEn : r.LabelKo) + string.Format(L.T(" (남은 파일 {0}개)", " ({0} leftovers)"), r.LeftCount);
        if (r.Cls == "Shared") r.Name = string.Format(L.T("알툴즈 공용 부분 (남은 파일 {0}개)", "ALTools shared parts ({0} leftovers)"), r.LeftCount);
        switch (r.Cls)
        {
            case "Target": case "Unlisted": r.Class = L.T("이스트소프트", "ESTsoft"); break;
            case "Protected": r.Class = L.T("이스트시큐리티", "ESTsecurity"); break;
            case "Extra": r.Class = r.Group == "Ad" ? L.T("광고 프로그램", "Ad program") : (L.En ? r.VendorEn : r.Vendor) != "" ? (L.En ? r.VendorEn : r.Vendor) : L.T("기타", "Other"); break;
            case "Leftover": case "Shared": r.Class = L.T("이스트소프트 남은 파일", "ESTsoft leftovers"); break;
            default: r.Class = L.T("의심", "Suspect"); break;
        }
        if (r.Token.StartsWith("P:")) r.Method = L.T("자동", "Auto");
        else r.Method = !r.CanUninstall ? (r.IsExtra ? L.T("직접", "By hand") : L.T("없음", "None")) : r.OpenOnly ? L.T("제거 창 열기", "Open uninstaller") : r.Quiet ? L.T("자동", "Auto") : L.T("제거 창", "Uninstaller");
        r.State = StateText(r.StateCode);
        r.Use = UseText(r.IsExtra ? r.UseBy[Audience] : r.UseCode);
        r.Advice = r.IsExtra ? (L.En ? r.AdviceByEn : r.AdviceBy)[Audience] : (L.En ? r.NoteEn : r.NoteKo);
        r.Notice = r.Antivirus ? AvNote : r.FreeForBusiness ? FreeNote : "";
    }

    // Picked by 전체 선택: every row that can be removed, except paid professional software
    // (an organisation may hold its licence; it is picked one by one). Antivirus trials rated
    // Paid (McAfee, Norton) stay in, as before.
    public static bool InSelectAll(Row r) { return r.Checkable && !(r.IsExtra && !r.Antivirus && r.UseBy[Audience] == "Paid"); }

    public static string UseText(string v)
    {
        switch (v)
        {
            case "Paid": return L.T("유료 (확인)", "Paid (check)");
            case "Licensed": return L.T("라이선스 필요", "Licence needed");
            case "Free": return L.T("무료", "Free");
            case "Ad": return L.T("광고 (삭제 권장)", "Ad (remove)");
            case "Tool": return L.T("설치 도구", "Installer tool");
            case "Remove": return L.T("삭제 대상", "To remove");
            case "Check": return L.T("확인 필요", "Check needed");
            default: return "-";
        }
    }

    public static string StateText(string v)
    {
        switch (v)
        {
            case "Running": return L.T("실행 중", "Running");
            case "Missing": return L.T("흔적만", "Entry only");
            case "Installed": return L.T("설치됨", "Installed");
            case "Leftover": return L.T("남은 파일", "Leftovers");
            default: return "";
        }
    }

    public static string FreeNote { get { return L.T("학교·기관 무료", "Free at schools and organisations"); } }
    public static string AvNote { get { return L.T("백신", "Antivirus"); } }

    // Full explanation of a row, shown when the pointer rests on it.
    public static string Explain(Row r)
    {
        if (r.IsAlt)
        {
            StringBuilder ab = new StringBuilder(r.Name + " - " + r.Purpose);
            if (r.AltFor != "") ab.Append("\n" + string.Format(L.T("{0} 대신 쓸 수 있습니다.", "Can be used instead of {0}."), ForLabel(r.AltFor)));
            if (r.Host != "") ab.Append("\n" + string.Format(L.T("공식 출처 {0}에서 최신 판을 받아 조용히 설치합니다", "Downloads the latest version from its official source {0} and installs it silently"), r.Host)
                                        + (r.SizeMB > 0 ? string.Format(L.T(" (약 {0} MB).", " (about {0} MB)."), r.SizeMB) : "."));
            else ab.Append("\n" + L.T("Windows에 들어 있어 내려받지 않습니다.", "Part of Windows; nothing is downloaded."));
            if (r.UseCode == "Free") ab.Append("\n" + L.T("기관 사용: 회사, 공공기관, 학교에서도 무료입니다.", "Use at organisations: free at companies, public institutions and schools too."));
            if (r.Note != "") ab.Append("\n" + r.Note);
            if (r.StateCode == "Installed" && r.Checkable) ab.Append("\n" + L.T("이미 설치되어 있습니다. 고르면 최신 판인지 확인하고, 오래되었으면 최신 판으로 업데이트합니다.", "Already installed. If picked, it is checked and updated when a newer version exists."));
            else if (r.StateCode == "Installed") ab.Append("\n" + L.T("이미 들어 있습니다.", "Already present."));
            if (r.Guide != "") ab.Append("\n" + L.T("두 번 누르면 안내(PDF)를 엽니다.", "Double-click to open the guide (PDF, in Korean)."));
            return ab.ToString();
        }
        StringBuilder sb = new StringBuilder(r.Name);
        if (r.Publisher != "") sb.Append(" (" + r.Publisher + ")");
        sb.Append("\n");
        if (r.Token.StartsWith("P:")) sb.Append(L.T("자동: 조용히 지우고 남은 폴더, 서비스, 바로 가기까지 정리합니다.", "Auto: removed silently, with leftover folders, services and shortcuts."));
        else if (r.Checkable && r.OpenOnly) sb.Append(L.T("제거 창 열기: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 직접 마치세요.", "Open uninstaller: after everything else, only its uninstall window is opened. You finish it."));
        else if (r.Checkable && r.Quiet) sb.Append(L.T("자동: 그 프로그램의 제거 도구로 조용히 지웁니다. 안 되면 제거 창을 엽니다.", "Auto: removed silently with its own uninstaller; if that fails, its uninstall window opens."));
        else if (r.Checkable) sb.Append(L.T("제거 창: 설치된 앱에서 [제거]를 누른 것과 같습니다.", "Uninstaller: the same as pressing [Uninstall] in Installed apps."));
        else if (r.IsExtra) sb.Append(L.T("직접: 이 도구로는 지우지 않습니다. 아래 안내에 적힌 방법으로 지우세요.", "By hand: the tool does not remove it. Remove it as the advice below says."));
        else sb.Append(L.T("제거 정보가 없어 지울 수 없습니다.", "It has no uninstall information and cannot be removed."));
        if (r.InstallDate != "") sb.Append("\n" + L.T("설치일: ", "Installed on: ") + r.InstallDate + (r.DateFrom == "folder" ? L.T(" (설치 폴더를 만든 날로 추정)", " (taken from the install folder's date)") : ""));
        if (r.StateCode == "Running") sb.Append("\n" + L.T("지금 실행 중입니다. 제거하면 먼저 닫힙니다.", "It is running now. It is closed first when removed."));
        else if (r.StateCode == "Missing") sb.Append("\n" + L.T("프로그램 파일은 없고 설치 정보만 남아 있습니다.", "Its program files are gone; only the install entry is left."));
        else if (r.StateCode == "Leftover") sb.Append("\n" + L.T("프로그램은 지워졌고 폴더 등 남은 파일만 있습니다.", "The program is gone; only leftover folders and files remain."));
        if (r.IsExtra)
        {
            sb.Append("\n" + AudienceNames[Audience] + ": " + (r.Advice != "" ? r.Advice : L.T("사용 조건을 확인하세요.", "Check its terms of use.")));
            if (r.Source.StartsWith("https://")) sb.Append("\n" + L.T("근거: ", "Source: ") + r.Source + (r.Checked != "" ? string.Format(L.T(" ({0} 확인)", " (checked {0})"), r.Checked) : ""));
        }
        else if (r.UseCode == "Licensed") sb.Append("\n" + L.T("기관 사용: 회사, 공공기관, 학교에서는 라이선스가 필요합니다 (알툴즈 라이선스 정책).", "Use at organisations: companies, public institutions and schools need a licence (ALTools licence policy)."));
        else if (r.UseCode == "Free") sb.Append("\n" + L.T("기관 사용: 어디서나 무료입니다 (알툴즈 라이선스 정책).", "Use at organisations: free everywhere (ALTools licence policy)."));
        else if (r.UseCode == "Tool") sb.Append("\n" + L.T("기관 사용: 알툴즈를 설치·업데이트하는 도구입니다.", "Use at organisations: a tool that installs and updates ALTools."));
        else if (r.UseCode == "Remove") sb.Append("\n" + L.T("기관 사용: 라이선스 정책에 무료로 나오지 않아 다른 알툴즈처럼 지웁니다.", "Use at organisations: the licence policy does not list it as free, so it is removed like the other ALTools."));
        if (r.Cls == "Suspect") sb.Append("\n" + L.T("이름이 AL·알로 시작하는 다른 회사 프로그램입니다. 게시자를 확인하세요.", "A program of another maker whose name starts with AL. Check its publisher."));
        if (r.Antivirus) sb.Append("\n" + L.T("백신입니다. 지우면 Windows 보안(Defender)이 대신 켜집니다.", "An antivirus program. If it is removed, Windows Security (Defender) takes over."));
        return sb.ToString();
    }

    public static string ForLabel(string key)
    {
        if (L.En) return key;
        switch (key)
        {
            case "ALZip": return "알집";
            case "ALSee": return "알씨";
            case "ALSong": return "알송";
            case "ALPDF": return "알PDF";
            case "ALCapture": return "알캡처";
            default: return key;
        }
    }

    public static string GroupHeader(string altFor)
    {
        if (altFor == "") return L.T("그 밖의 추천 (기관에서도 무료)", "More recommendations (free at organisations too)");
        return L.En ? "Instead of " + altFor : ForLabel(altFor) + " 대신";
    }

    static int Rank(Row r)
    {
        if (r.Token.StartsWith("P:")) return r.Cls == "Target" ? 0 : 1;
        if (r.Cls == "Protected") return 2;
        if (r.Cls == "Unlisted") return 3;
        if (r.IsExtra) return r.Group == "Ad" ? 4 : r.UseBy[Audience] == "Licensed" ? 5 : r.UseBy[Audience] == "Paid" ? 6 : 7;
        return 8;
    }

    public const string Repo = "rubidus-api/eggcleaner";
    public static string ReleasesUrl { get { return "https://github.com/" + Repo + "/releases/latest"; } }

    // The newest release tag: GitHub redirects releases/latest to .../tag/<tag> (no API call, no token).
    public static string LatestTag()
    {
        ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol | (SecurityProtocolType)3072;
        HttpWebRequest r = (HttpWebRequest)WebRequest.Create(ReleasesUrl);
        r.Method = "HEAD"; r.AllowAutoRedirect = false; r.UserAgent = "eggcleaner"; r.Timeout = 15000;
        using (HttpWebResponse resp = (HttpWebResponse)r.GetResponse())
        {
            string loc = resp.Headers["Location"] ?? "";
            int i = loc.LastIndexOf("/tag/");
            if (i < 0) throw new InvalidOperationException(L.T("릴리스 정보를 읽지 못했습니다", "Could not read the release information"));
            return Uri.UnescapeDataString(loc.Substring(i + 5));
        }
    }

    // 1: the release is newer, 0: the same, -1: this copy is newer, -2: the tag is not a version.
    public static int CompareToCurrent(string tag, Version current)
    {
        Version v;
        string t = (tag ?? "").Trim().TrimStart('v', 'V');
        if (!Version.TryParse(t, out v)) return -2;
        Version c = new Version(current.Major, current.Minor, Math.Max(0, current.Build));
        Version n = new Version(v.Major, v.Minor, Math.Max(0, v.Build));
        return n.CompareTo(c) > 0 ? 1 : n.CompareTo(c) == 0 ? 0 : -1;
    }

    public int Remove(List<string> tokens, Action<string> onLine) { return Remove(tokens, onLine, true); }

    // includeShared = false: install alternatives only; the shared ALTools parts are never touched then.
    public int Remove(List<string> tokens, Action<string> onLine, bool includeShared)
    {
        try { if (File.Exists(CancelFile)) File.Delete(CancelFile); } catch { }
        string sel = Path.Combine(Dir, "select.txt");
        List<string> lines = new List<string>(tokens);
        if (includeShared) lines.Add("P:ALToolsShared");   // shared folders go only when nothing else needs them
        File.WriteAllLines(sel, lines.ToArray(), new UTF8Encoding(false));
        List<string> a = new List<string>();
        a.Add("-Mode"); a.Add("Remove"); a.Add("-Yes"); a.Add("-NoElevate");
        a.Add("-SelectFile"); a.Add(sel);
        a.Add("-CancelFile"); a.Add(CancelFile);
        a.Add("-Lang"); a.Add(L.En ? "en" : "ko");
        // "@@REC|part|text" is for the log the user may save later; it is not shown.
        return Run(a, delegate(string line) {
            if (line.StartsWith("@@REC|")) { Record(line.Substring(6)); return; }
            if (!line.StartsWith("@@")) Record("S|" + line);
            onLine(line);
        });
    }

    // Quote for CommandLineToArgvW rules.
    public static string JoinArgs(List<string> list)
    {
        StringBuilder sb = new StringBuilder();
        foreach (string a in list)
        {
            if (sb.Length > 0) sb.Append(' ');
            if (a.Length > 0 && a.IndexOfAny(new char[] { ' ', '\t', '"' }) < 0) { sb.Append(a); continue; }
            sb.Append('"');
            int bs = 0;
            foreach (char c in a)
            {
                if (c == '\\') { bs++; continue; }
                if (c == '"') { sb.Append('\\', bs * 2 + 1); sb.Append('"'); bs = 0; continue; }
                sb.Append('\\', bs); bs = 0; sb.Append(c);
            }
            sb.Append('\\', bs * 2);
            sb.Append('"');
        }
        return sb.ToString();
    }
}

// A scrolling panel that does not jump to the focused control.
class StillPanel : Panel
{
    protected override Point ScrollToControl(Control activeControl) { return DisplayRectangle.Location; }
}

// The log box: long lines wrap at the box's width. New lines are followed only while its end is
// in view; scrolled up (or with text selected), what is being read stays where it is.
class LogBox : TextBox
{
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    const int EM_GETSEL = 0xB0, EM_SETSEL = 0xB1, EM_LINESCROLL = 0xB6, EM_GETLINECOUNT = 0xBA, EM_GETFIRSTVISIBLELINE = 0xCE, WM_SETREDRAW = 0x0B;
    bool following = true;

    public LogBox()
    {
        Multiline = true; ReadOnly = true; WordWrap = true; ScrollBars = ScrollBars.Vertical;
        Font = new Font("Consolas", 8.5f); BorderStyle = BorderStyle.None;
    }

    int Send(int m, int w, int l) { return (int)SendMessage(Handle, m, (IntPtr)w, (IntPtr)l).ToInt64(); }
    public int FirstLine { get { return Send(EM_GETFIRSTVISIBLELINE, 0, 0); } }
    public int LineTotal { get { return Send(EM_GETLINECOUNT, 0, 0); } }
    int Shown { get { return Math.Max(1, ClientSize.Height / Math.Max(1, Font.Height)); } }
    // The last line is the empty one after the last line break: it need not be in view.
    public bool AtEnd { get { return FirstLine + Shown >= LineTotal - 1; } }
    public bool Following { get { return following; } }
    public void ScrollLines(int n) { Send(EM_LINESCROLL, 0, n); following = AtEnd; }
    void ToEnd() { Send(EM_LINESCROLL, 0, LineTotal); }

    public void AddLine(string line)
    {
        if (!IsHandleCreated || (following && SelectionLength == 0)) { AppendText(line + Environment.NewLine); if (IsHandleCreated) ToEnd(); return; }
        int first = FirstLine, start = SelectionStart, len = SelectionLength;
        Send(WM_SETREDRAW, 0, 0);
        try
        {
            AppendText(line + Environment.NewLine);
            Send(EM_SETSEL, start, start + len);
            Send(EM_LINESCROLL, 0, first - FirstLine);
        }
        finally { Send(WM_SETREDRAW, 1, 0); Invalidate(); }
    }

    public void Reset() { Clear(); following = true; }

    protected override void OnResize(EventArgs e)
    {
        base.OnResize(e);
        if (IsHandleCreated && following) ToEnd();   // the lines are wrapped anew
    }

    protected override void WndProc(ref Message m)
    {
        base.WndProc(ref m);
        // WM_VSCROLL, WM_MOUSEWHEEL, WM_KEYUP, WM_LBUTTONUP: the user may have moved the view.
        if (m.Msg == 0x115 || m.Msg == 0x20A || m.Msg == 0x101 || m.Msg == 0x202) following = AtEnd;
    }

    // For the self-test: wrap, follow, stay, follow again, narrower while following.
    public static string Check()
    {
        using (Form f = new Form())
        {
            LogBox b = new LogBox();
            b.SetBounds(0, 0, 600, 110); f.Controls.Add(b);
            IntPtr h = f.Handle; h = b.Handle;
            StringBuilder o = new StringBuilder();
            b.AddLine(new string('a', 20) + " " + string.Join(" ", new string[] { "가나다라마바사", "아자차카타파하", "longer words here", "C:\\Program Files (x86)\\ESTsoft\\ALCapture\\unins000.exe", "/VERYSILENT /SUPPRESSMSGBOXES" }));
            int wide = b.LineTotal; b.Width = 250; int narrow = b.LineTotal; b.Width = 600;
            o.Append(narrow > wide && b.LineTotal == wide ? "wrap" : "nowrap");
            for (int i = 0; i < 40; i++) b.AddLine("line " + i);
            o.Append(b.AtEnd && b.Following ? ",follow" : ",lost");
            b.ScrollLines(-20); int first = b.FirstLine; b.AddLine("new"); b.AddLine("new");
            o.Append(b.FirstLine == first && !b.AtEnd ? ",stay" : ",jump");
            b.Select(5, 4); b.AddLine("new");
            o.Append(b.SelectionStart == 5 && b.SelectionLength == 4 ? ",sel" : ",nosel");
            b.Select(0, 0); b.ScrollLines(100); b.AddLine("new");
            o.Append(b.AtEnd && b.Following ? ",again" : ",lost");
            for (int i = 0; i < 10; i++) b.AddLine(new string('x', 30) + " " + new string('y', 30));
            b.Width = 200; b.AddLine("new");
            o.Append(b.AtEnd && b.Following ? ",narrow" : ",lost");
            b.Height = 60; b.AddLine("new");
            o.Append(b.AtEnd && b.Following ? ",low" : ",lost");
            return o.ToString();
        }
    }
}

class MainForm : Form
{
    readonly Backend backend;
    readonly CheckBox selectAll = new CheckBox();
    readonly Button removeButton = new Button();
    readonly Button rescanButton = new Button();
    readonly Button saveButton = new Button();
    readonly Button logsButton = new Button();
    readonly ToolTip tips = new ToolTip();
    readonly ListView list = new ListView();
    readonly ListView altList = new ListView();
    readonly TabControl tabs = new TabControl();
    readonly CheckBox altOn = new CheckBox();
    readonly Button stopButton = new Button();
    readonly Button fontButton = new Button();
    readonly Button versionButton = new Button();
    readonly Label audienceLabel = new Label();
    readonly ComboBox audienceBox = new ComboBox();
    readonly Button altInstallButton = new Button();
    readonly ProgressBar progress = new ProgressBar();
    readonly LogBox logBox = new LogBox();
    readonly Label status = new Label();
    bool syncing, busy, filling, settingAll, testMode, removing, stopAsked;

    readonly Button koButton = new Button();
    readonly Button enButton = new Button();
    readonly Label altHint = new Label();
    readonly TabPage removePage = new TabPage();
    readonly TabPage altPage = new TabPage();

    public MainForm(Backend b)
    {
        backend = b;
        using (Stream ico = Assembly.GetExecutingAssembly().GetManifestResourceStream("eggcleaner.ico"))
            if (ico != null) Icon = new Icon(ico);
        Font = new Font("Malgun Gothic", 9f);
        AutoScaleMode = AutoScaleMode.Dpi;
        Size = new Size(900, 560);
        MinimumSize = new Size(240, 200);
        StartPosition = FormStartPosition.CenterScreen;

        // The top bar and the status line always stay visible; the list and log sit
        // in a scrolling panel that scrolls instead of squeezing on small screens.
        StillPanel root = new StillPanel();
        root.Dock = DockStyle.Fill; root.AutoScroll = true; root.AutoScrollMinSize = new Size(280, 150);

        // Top bar: the commands wrap onto more lines when the window is narrow; the
        // language switch (KO | EN) keeps the top right corner.
        TableLayoutPanel topRow = new TableLayoutPanel();
        topRow.Dock = DockStyle.Top; topRow.AutoSize = true; topRow.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        topRow.ColumnCount = 2; topRow.RowCount = 1; topRow.Margin = Padding.Empty; topRow.Padding = Padding.Empty;
        topRow.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100f));
        topRow.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        topRow.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        FlowLayoutPanel top = new FlowLayoutPanel();
        top.Dock = DockStyle.Fill; top.AutoSize = true; top.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        top.Padding = new Padding(2); top.Margin = Padding.Empty; top.WrapContents = true;
        FlowLayoutPanel langBar = new FlowLayoutPanel();
        langBar.AutoSize = true; langBar.AutoSizeMode = AutoSizeMode.GrowAndShrink; langBar.WrapContents = false;
        langBar.Anchor = AnchorStyles.Top | AnchorStyles.Right; langBar.Margin = new Padding(2, 2, 4, 2); langBar.Padding = Padding.Empty;
        foreach (Button lb in new Button[] { koButton, enButton })
        {
            lb.AutoSize = true; lb.AutoSizeMode = AutoSizeMode.GrowAndShrink; lb.MinimumSize = Size.Empty;
            lb.FlatStyle = FlatStyle.Flat; lb.FlatAppearance.BorderSize = 1; lb.Padding = new Padding(3, 0, 3, 0); lb.Margin = new Padding(0, 2, 0, 2);
            langBar.Controls.Add(lb);
        }
        koButton.Text = "KO"; enButton.Text = "EN";
        koButton.Click += delegate { SetLanguage(false); };
        enButton.Click += delegate { SetLanguage(true); };
        topRow.Controls.Add(top, 0, 0); topRow.Controls.Add(langBar, 1, 0);

        selectAll.AutoSize = true; selectAll.Margin = new Padding(4, 6, 6, 2);
        selectAll.CheckedChanged += delegate { if (!syncing) SetAllWithNotice(selectAll.Checked); };
        removeButton.AutoSize = true; removeButton.Font = new Font(Font, FontStyle.Bold);
        removeButton.Margin = new Padding(2);
        removeButton.Click += delegate { DoRemove(); };
        rescanButton.AutoSize = true; rescanButton.Margin = new Padding(2);
        rescanButton.Click += delegate { StartScan(); };
        saveButton.Click += delegate { DoSaveLog(); };
        logsButton.AutoSize = true; logsButton.Margin = new Padding(2);
        logsButton.Click += delegate {
            try { string nl = backend.NewestLog(); if (nl != "") Process.Start("notepad.exe", "\"" + nl + "\""); else MessageBox.Show(this, L.T("저장한 로그가 없습니다. [로그 저장]을 누르면 저장합니다.", "There is no saved log. [Save log] saves one."), Text); }
            catch { }
        };
        stopButton.AutoSize = true; stopButton.Margin = new Padding(2); stopButton.Enabled = false;
        stopButton.Click += delegate {
            if (!removing || stopAsked) return;
            stopAsked = true; stopButton.Enabled = false;
            backend.RequestCancel();
            status.Text = L.T("중단 요청: 지금 하던 항목을 마치는 중입니다...", "Stop requested: finishing the current item...");
        };
        altOn.AutoSize = true; altOn.Margin = new Padding(8, 6, 4, 2);
        audienceLabel.AutoSize = true; audienceLabel.Margin = new Padding(8, 8, 0, 2);
        audienceBox.DropDownStyle = ComboBoxStyle.DropDownList; audienceBox.Margin = new Padding(2, 4, 4, 2);
        audienceBox.SelectedIndexChanged += delegate { if (settingTexts) return; Backend.Audience = audienceBox.SelectedIndex; ApplyAudience(); };
        altOn.CheckedChanged += delegate {
            if (altOn.Checked) { tabs.SelectedIndex = 1; return; }
            filling = true;
            foreach (ListViewItem it in altList.Items) it.Checked = false;
            filling = false;
        };
        fontButton.Click += delegate {
            string m = L.T("글꼴은 이 프로그램이 지우지 않습니다. 한컴오피스나 MS 오피스와 함께 설치된 글꼴까지 지울 위험이 있기 때문입니다.\n\n"
                     + "교육부와 한국교육학술정보원의 교육저작권지원센터에서 다음을 받을 수 있습니다.\n"
                     + "- 교육기관 글꼴(폰트) 점검 프로그램: 설치된 글꼴 중 유료·개인용 글꼴을 찾아 줍니다.\n"
                     + "- 학교 안심글꼴: 개인, 학교, 기관, 기업 누구나 목적 제한 없이 무료로 쓸 수 있습니다(OFL).\n\n"
                     + "교육저작권지원센터(copyright.keris.or.kr)를 열까요?",
                       "This program does not remove fonts: it could also remove fonts installed with Hancom Office or Microsoft Office.\n\n"
                     + "In Korea, the Education Copyright Support Center of the Ministry of Education and KERIS offers:\n"
                     + "- a font check program for educational institutions, which finds paid and personal-use fonts;\n"
                     + "- the school safe fonts (학교 안심글꼴), free for anyone, for any purpose (OFL).\n\n"
                     + "Open the Education Copyright Support Center (copyright.keris.or.kr, in Korean)?");
            if (MessageBox.Show(this, m, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                try { Process.Start("https://copyright.keris.or.kr/"); } catch { }
        };
        versionButton.Click += delegate { CheckVersion(); };
        top.Controls.AddRange(new Control[] { selectAll, removeButton, stopButton, rescanButton, audienceLabel, audienceBox, altOn, saveButton, logsButton, fontButton, versionButton });
        // Buttons as wide as their text (N-P: space): no default 75-pixel minimum, a small padding.
        foreach (Control c in top.Controls)
        {
            Button bt = c as Button;
            if (bt == null) continue;
            bt.AutoSize = true; bt.AutoSizeMode = AutoSizeMode.GrowAndShrink; bt.MinimumSize = Size.Empty;
            bt.Padding = new Padding(4, 0, 4, 0); bt.Margin = new Padding(2);
        }

        list.Dock = DockStyle.Fill; list.View = View.Details; list.CheckBoxes = true; list.FullRowSelect = true;
        list.ShowItemToolTips = true; list.BorderStyle = BorderStyle.None;
        for (int c = 0; c < 9; c++) list.Columns.Add("", 80);
        list.ItemCheck += delegate(object s, ItemCheckEventArgs e) {
            Row r = list.Items[e.Index].Tag as Row;
            if (filling) return;
            if (busy || r == null || !r.Checkable) e.NewValue = e.CurrentValue;
        };
        list.ItemChecked += delegate(object s, ItemCheckedEventArgs e) {
            // While the list is filled, Windows reports items before their row is attached.
            if (filling) return;
            SyncSelectAll();
            if (settingAll || !e.Item.Checked) return;
            Row r = e.Item.Tag as Row;
            if (r != null && r.Notice != "")
            {
                string msg = RowNotice(r);
                BeginInvoke(new Action(delegate { MessageBox.Show(this, msg, Text, MessageBoxButtons.OK, MessageBoxIcon.Information); }));
            }
        };

        // Alternatives: grouped by the product they replace; one pick per purpose in a group.
        altList.Dock = DockStyle.Fill; altList.View = View.Details; altList.CheckBoxes = true; altList.FullRowSelect = true;
        altList.ShowItemToolTips = true; altList.BorderStyle = BorderStyle.None; altList.ShowGroups = true;
        for (int c = 0; c < 7; c++) altList.Columns.Add("", 80);
        altList.ItemCheck += delegate(object s, ItemCheckEventArgs e) {
            Row r = altList.Items[e.Index].Tag as Row;
            if (filling) return;
            if (busy || r == null || !r.Checkable) { e.NewValue = e.CurrentValue; return; }
            if (e.NewValue == CheckState.Checked && !altOn.Checked) BeginInvoke(new Action(delegate { altOn.Checked = true; }));
        };
        altList.DoubleClick += delegate {
            if (altList.SelectedItems.Count == 0) return;
            Row g = altList.SelectedItems[0].Tag as Row;
            if (g != null && g.Guide != "") try { Process.Start(g.Guide); } catch { }
        };
        altList.ItemChecked += delegate(object s, ItemCheckedEventArgs e) {
            if (filling || !e.Item.Checked) return;
            Row r = e.Item.Tag as Row;
            if (r == null) return;
            filling = true;
            foreach (ListViewItem it in altList.Items)
            {
                Row o = it.Tag as Row;
                if (it != e.Item && o != null && o.AltFor == r.AltFor && o.PurposeKo == r.PurposeKo) it.Checked = false;
            }
            filling = false;
        };
        removePage.Controls.Add(list);
        FlowLayoutPanel altBar = new FlowLayoutPanel();
        altBar.Dock = DockStyle.Top; altBar.AutoSize = true; altBar.AutoSizeMode = AutoSizeMode.GrowAndShrink; altBar.WrapContents = true;
        altInstallButton.AutoSize = true; altInstallButton.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        altInstallButton.MinimumSize = Size.Empty; altInstallButton.Padding = new Padding(4, 0, 4, 0); altInstallButton.Margin = new Padding(2);
        altInstallButton.Click += delegate { DoInstallAlts(); };
        altHint.AutoSize = true; altHint.Margin = new Padding(6, 7, 2, 2);
        altBar.Controls.Add(altInstallButton); altBar.Controls.Add(altHint);
        altPage.Controls.Add(altList); altPage.Controls.Add(altBar);
        tabs.Dock = DockStyle.Fill; tabs.TabPages.Add(removePage); tabs.TabPages.Add(altPage);

        progress.Dock = DockStyle.Bottom; progress.Height = 10; progress.Visible = false;
        progress.Style = ProgressBarStyle.Marquee; progress.MarqueeAnimationSpeed = 30;

        logBox.Dock = DockStyle.Fill;
        // Status line (N-L2): one line high from the font at any DPI; when the window is too
        // narrow for the message it grows to at most three lines instead of cutting it off.
        status.Dock = DockStyle.Bottom; status.AutoSize = false; status.Padding = new Padding(4, 2, 4, 2);
        status.TextAlign = ContentAlignment.TopLeft; status.AutoEllipsis = false;
        status.TextChanged += delegate { FitStatus(); };
        status.Resize += delegate { FitStatus(); };

        // List above, log below; the user drags the divider. Both shrink in proportion.
        SplitContainer split = new SplitContainer();
        split.Dock = DockStyle.Fill; split.Orientation = Orientation.Horizontal;
        split.FixedPanel = FixedPanel.None; split.Panel1MinSize = 60; split.Panel2MinSize = 0;
        split.SplitterWidth = 5; split.BorderStyle = BorderStyle.FixedSingle;
        split.Panel1.Controls.Add(tabs); split.Panel2.Controls.Add(logBox);

        root.Controls.Add(split);
        Controls.Add(root); Controls.Add(progress); Controls.Add(status); Controls.Add(topRow);
        ApplyTexts();
        Load += delegate {
            try {
                // Eight lines of log, but never more than half of the height.
                int logHeight = Math.Min(8 * logBox.Font.Height + 6, split.Height / 2);
                split.SplitterDistance = Math.Max(split.Panel1MinSize, split.Height - logHeight - split.SplitterWidth);
            } catch { }
        };
        Shown += delegate { StartScan(); };
        // Closing while the hidden script runs would leave uninstallers going on unseen.
        FormClosing += delegate(object s, FormClosingEventArgs e) {
            if (!busy || testMode) return;
            e.Cancel = true;
            MessageBox.Show(this, removing ? L.T("제거하는 중에는 닫을 수 없습니다. [중단]을 누르면 지금 하던 항목까지만 마치고 멈춥니다. 멈춘 뒤에 닫으세요.",
                                                 "The window cannot close while removing. [Stop] finishes the current item and stops; close it after that.")
                                           : L.T("지금 하는 일이 끝난 뒤에 닫을 수 있습니다.", "It can close when the current work is over."), Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
        };
    }

    bool settingTexts;
    static readonly string[] ListHeadKo = { "이름", "버전", "설치일", "상태", "기관 사용", "구분", "방식", "게시자", "안내" };
    static readonly string[] ListHeadEn = { "Name", "Version", "Installed", "State", "Use at organisations", "Group", "Method", "Publisher", "Advice" };
    static readonly string[] AltHeadKo = { "프로그램", "용도", "기관 사용", "크기", "출처", "상태", "안내" };
    static readonly string[] AltHeadEn = { "Program", "Purpose", "Use at organisations", "Size", "Source", "State", "Note" };

    // Every fixed text of the window in its language; the rows are relabelled in place (picks stay).
    void ApplyTexts()
    {
        settingTexts = true;
        try
        {
            Text = L.T("알닦이 (eggcleaner)", "eggcleaner");
            selectAll.Text = L.T("전체 선택", "Select all");
            removeButton.Text = L.T("제거", "Remove");
            tips.SetToolTip(removeButton, L.T("체크한 항목을 한꺼번에 지웁니다", "Removes every checked item"));
            rescanButton.Text = L.T("다시 검색", "Scan again");
            saveButton.Text = L.T("로그 저장", "Save log");
            tips.AutoPopDelay = 30000;   // long enough to read the list below
            tips.SetToolTip(saveButton, L.T(
                "지금까지의 처리 기록과 이 PC의 정보를 로그 파일 하나로 저장합니다.\n\n"
              + "담기는 정보:\n"
              + "- 컴퓨터 이름, IP, Windows, CPU, 램, 디스크, 그래픽카드와 VRAM\n"
              + "- 네트워크 장치의 이름, MAC 주소, IP\n"
              + "- 발견한 점검 대상 프로그램\n"
              + "- 처리 결과와 자세한 처리 과정\n"
              + "- 새로 설치한 추천 프로그램과 그 결과\n"
              + "- 저장할 때 PC에 설치되어 있는 프로그램 전체\n\n"
              + "본인이 처리 기록을 확인하거나, 담당자의 요청이 있을 때 제출하기 위한 파일입니다.\n"
              + "이 단추를 누르지 않으면 저장하지 않으며, 어디로도 보내지 않습니다.",
                "Saves what was done so far and this PC's information in one log file.\n\n"
              + "It holds:\n"
              + "- computer name, IP, Windows, CPU, RAM, disks, graphics cards and VRAM\n"
              + "- network devices with their names, MAC addresses and IPs\n"
              + "- the programs found\n"
              + "- the results and the detailed steps\n"
              + "- the recommended programs installed and their results\n"
              + "- every program installed on the PC when saved\n\n"
              + "It is for checking what was done yourself, or for handing in when the person in charge asks for it.\n"
              + "Nothing is saved without this button, and nothing is sent anywhere."));
            logsButton.Text = L.T("로그 열기", "Open log");
            tips.SetToolTip(logsButton, L.T("저장해 둔 로그 가운데 가장 최근 것을 엽니다", "Opens the newest saved log"));
            stopButton.Text = L.T("중단", "Stop");
            tips.SetToolTip(stopButton, L.T("지금 하던 항목까지만 마치고 멈춥니다", "Finishes the current item, then stops"));
            altOn.Text = L.T("제거 후 추천 프로그램 설치", "Install recommended programs after removal");
            tips.SetToolTip(altOn, L.T("기관에서도 무료인 프로그램을 공식 사이트에서 받아 설치합니다 ([추천 프로그램] 탭에서 고름)",
                                       "Downloads programs that are free at organisations too from their official sites and installs them (pick them on the [Recommended programs] tab)"));
            audienceLabel.Text = L.T("쓰는 곳", "Used at");
            int aud = Backend.Audience;
            audienceBox.Items.Clear(); audienceBox.Items.AddRange(Backend.AudienceNames); audienceBox.SelectedIndex = aud;
            int widest = 0;
            foreach (string n in Backend.AudienceNames) widest = Math.Max(widest, TextRenderer.MeasureText(n, Font).Width);
            audienceBox.Width = widest + SystemInformation.VerticalScrollBarWidth + 12;
            tips.SetToolTip(audienceBox, L.T("같은 프로그램도 회사, 공공기관, 학교마다 사용 조건이 다릅니다. 고른 곳에 맞춰 안내합니다",
                                             "The same program can have other terms at a company, a public institution or a school. The advice follows the place picked here"));
            fontButton.Text = L.T("글꼴 안내", "Fonts");
            tips.SetToolTip(fontButton, L.T("유료 글꼴 점검과 누구나 무료인 학교 안심글꼴 안내", "How to check for paid fonts, and fonts free for anyone"));
            versionButton.Text = L.T("새 판 확인", "Check for updates");
            tips.SetToolTip(versionButton, L.T("GitHub 릴리스에서 알닦이의 최신 판을 확인합니다", "Checks GitHub releases for the latest eggcleaner"));
            tips.SetToolTip(koButton, "한국어"); tips.SetToolTip(enButton, "English");
            koButton.Font = new Font(Font, L.En ? FontStyle.Regular : FontStyle.Bold);
            enButton.Font = new Font(Font, L.En ? FontStyle.Bold : FontStyle.Regular);
            koButton.BackColor = L.En ? SystemColors.Control : SystemColors.Highlight; koButton.ForeColor = L.En ? SystemColors.ControlText : SystemColors.HighlightText;
            enButton.BackColor = L.En ? SystemColors.Highlight : SystemColors.Control; enButton.ForeColor = L.En ? SystemColors.HighlightText : SystemColors.ControlText;
            string[] lh = L.En ? ListHeadEn : ListHeadKo, ah = L.En ? AltHeadEn : AltHeadKo;
            for (int c = 0; c < lh.Length; c++) list.Columns[c].Text = lh[c];
            for (int c = 0; c < ah.Length; c++) altList.Columns[c].Text = ah[c];
            removePage.Text = L.T("점검할 프로그램", "Programs to review");
            altPage.Text = L.T("추천 프로그램", "Recommended programs");
            altInstallButton.Text = L.T("고른 프로그램만 설치", "Install the picked programs only");
            tips.SetToolTip(altInstallButton, L.T("아무것도 지우지 않고, 아래에서 고른 프로그램만 설치합니다", "Removes nothing; installs only the programs picked below"));
            altHint.Text = L.T("또는 위의 [제거 후 추천 프로그램 설치]에 체크하고 [제거]를 누르면 지운 뒤 설치합니다.",
                               "Or check [Install recommended programs after removal] above and press [Remove]: they are installed after the removal.");
        }
        finally { settingTexts = false; }
    }

    // The KO / EN switch: relabel everything in place and remember the choice.
    public void SetLanguage(bool en)
    {
        if (L.En == en) return;
        L.En = en;
        ApplyTexts();
        Relabel();
        if (!busy && scanned) status.Text = ScanStatus();
        if (!testMode) Program.SaveLanguage(en);
    }

    void Relabel()
    {
        list.BeginUpdate();
        foreach (ListViewItem it in list.Items)
        {
            Row r = it.Tag as Row;
            if (r == null) continue;
            Backend.Localize(r);
            string[] cells = ListCells(r);
            for (int c = 0; c < cells.Length; c++) it.SubItems[c].Text = cells[c];
            it.ToolTipText = Backend.Explain(r);
        }
        list.EndUpdate();
        FitColumns(list, list.Items.Count > 0, true);
        // Group headers cannot be renamed in place (the list then hands out empty items):
        // the recommended list is built again from its rows, with the same picks.
        List<Row> alts = new List<Row>();
        foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (r != null) { Backend.Localize(r); alts.Add(r); } }
        FillAlts(alts, true);
    }

    static string[] ListCells(Row r) { return new string[] { r.Name, r.Version, r.InstallDate, r.State, r.Use, r.Class, r.Method, r.Publisher, r.Advice }; }
    static string[] AltCells(Row r)
    {
        return new string[] { r.Name, r.Purpose, r.Use, r.SizeMB > 0 ? r.SizeMB + " MB" : "-", r.Host == "" ? "Windows" : r.Host, r.State, r.Note };
    }

    // Fit each column to its content and header; long names wrap into the tooltip.
    static void FitColumns(ListView lv, bool hasRows, bool capFirst)
    {
        for (int c = 0; c < lv.Columns.Count; c++)
        {
            lv.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.HeaderSize);
            int header = lv.Columns[c].Width;
            if (hasRows) lv.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.ColumnContent);
            int w = Math.Max(header, lv.Columns[c].Width);
            lv.Columns[c].Width = capFirst && c == 0 ? Math.Min(w + 8, 260) : w + 4;
        }
        // The last column takes the rest of the width (no needless horizontal scroll bar).
        if (lv.Columns.Count > 0) lv.Columns[lv.Columns.Count - 1].Width = -2;
    }

    void Log(string line)
    {
        if (IsDisposed || Disposing) return;
        if (InvokeRequired) { try { BeginInvoke(new Action<string>(Log), line); } catch (InvalidOperationException) { } return; }
        int done, total; string text;
        if (line != null && line.StartsWith("@@SCAN|"))
        {
            if (Backend.IsProgress("@@PROGRESS|" + line.Substring(7), out done, out total, out text) && total > 0)
            {
                progress.Style = ProgressBarStyle.Continuous;
                progress.Maximum = total; progress.Value = Math.Min(done, total);
                status.Text = string.Format(L.T("점검할 프로그램을 찾는 중 ({0}/{1}): {2}", "Looking for programs to review ({0}/{1}): {2}"), done, total, text);
            }
            return;
        }
        if (Backend.IsProgress(line, out done, out total, out text))
        {
            if (total > 0)
            {
                progress.Style = ProgressBarStyle.Continuous;
                progress.Maximum = total; progress.Value = Math.Min(done, total);
            }
            if (!stopAsked) status.Text = string.Format(L.T("제거하는 중 ({0}/{1}): {2}", "Working ({0}/{1}): {2}"), done, total, text);
            return;
        }
        logBox.AddLine(line);
    }

    bool fittingStatus;
    const TextFormatFlags StatusFlags = TextFormatFlags.WordBreak | TextFormatFlags.TextBoxControl | TextFormatFlags.NoPadding;

    // Height of the status line for its text and width: whole lines, one to three.
    void FitStatus()
    {
        if (fittingStatus) return;
        fittingStatus = true;
        try
        {
            int w = Math.Max(40, status.ClientSize.Width - status.Padding.Horizontal - 8);
            Size one = TextRenderer.MeasureText("가Ag", status.Font, new Size(w, 0), StatusFlags);
            Size need = TextRenderer.MeasureText(status.Text == "" ? " " : status.Text, status.Font, new Size(w, 0), StatusFlags);
            int lines = Math.Max(1, Math.Min(3, (need.Height + one.Height - 1) / one.Height));
            int h = lines * one.Height + status.Padding.Vertical + 4;
            if (status.Height != h)
            {
                status.Height = h;
                // Changed inside the form's own layout pass: dock again once it is over,
                // or the taller line hangs below the window's edge.
                if (IsHandleCreated) BeginInvoke(new Action(delegate { PerformLayout(); }));
                else PerformLayout();
            }
            tips.SetToolTip(status, status.Text);
        }
        finally { fittingStatus = false; }
    }

    // For the self-test: does the status line show its whole text?
    public string StatusCheck(int width, string text)
    {
        ClientSize = new Size(width, ClientSize.Height);
        status.Text = text;
        FitStatus();
        int w = Math.Max(40, status.ClientSize.Width - status.Padding.Horizontal - 8);
        Size need = TextRenderer.MeasureText(text, status.Font, new Size(w, 0), StatusFlags);
        PerformLayout();
        bool inside = status.Bottom <= ClientSize.Height && status.Top >= 0;
        return (need.Height <= status.ClientSize.Height - status.Padding.Vertical && inside ? "fits" : "cut") + "|" + status.Height + "|" + need.Height + "|" + status.Bottom + "/" + ClientSize.Height;
    }

    void SetBusy(bool on, string text)
    {
        busy = on;
        removeButton.Enabled = rescanButton.Enabled = saveButton.Enabled = selectAll.Enabled = altOn.Enabled = altInstallButton.Enabled = !on;
        if (!on) { removing = false; stopAsked = false; }
        stopButton.Enabled = on && removing && !stopAsked;
        progress.Visible = on;
        if (on) { progress.Style = ProgressBarStyle.Marquee; progress.Value = 0; }
        // The window stays usable while it works (lists scroll, tooltips show); only the
        // buttons that would start something new are off. No wait cursor over the whole window.
        status.Text = text;
    }

    void SetAll(bool on)
    {
        settingAll = true;
        // On: add every eligible row and keep what was picked by hand. Off: clear every row.
        foreach (ListViewItem it in list.Items)
        {
            Row r = it.Tag as Row;
            if (r == null || !r.Checkable) continue;
            if (!on) it.Checked = false;
            else if (Backend.InSelectAll(r)) it.Checked = true;
        }
        settingAll = false;
    }

    void SetAllWithNotice(bool on)
    {
        SetAll(on);
        string msg = AllNotice(on);
        if (msg != "" && !testMode) MessageBox.Show(this, msg, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    public static string RowNotice(Row r)
    {
        if (r.Antivirus)
            return L.T("'" + r.Name + "'은(는) 백신 프로그램입니다.\n기관에서 쓰려면 기업용 라이선스가 필요합니다.\n지우면 Windows 보안(Defender)이 대신 켜집니다.",
                       "'" + r.Name + "' is an antivirus program.\nOrganisations need a business licence to use it.\nIf it is removed, Windows Security (Defender) takes over.");
        return L.T("'" + r.Name + "'은(는) 학교, 공공기관, 회사에서도 무료로 쓸 수 있는 제품입니다.\n(알툴즈 라이선스 정책: 알캡처, 알송은 어디서나 무료)\n꼭 지워야 하는지 확인하세요.",
                   "'" + r.Name + "' is free to use at schools, public institutions and companies too.\n(ALTools licence policy: ALCapture and ALSong are free everywhere)\nCheck that it really has to go.");
    }

    // Text for select-all (on) or clear-all (off); empty when no row has a note.
    public string AllNotice(bool on)
    {
        StringBuilder sb = new StringBuilder();
        foreach (ListViewItem it in list.Items)
        {
            Row r = it.Tag as Row;
            if (r != null && r.Checkable && r.Notice != "" && (!on || Backend.InSelectAll(r))) sb.AppendFormat("- {0}: {1}\n", r.Name, r.Notice);
        }
        if (sb.Length == 0) return "";
        return (on ? L.T("전체 선택했습니다. 아래 항목도 함께 선택되었으니 확인하세요.\n\n", "Selected all. The items below are selected too; please check them.\n\n")
                   : L.T("전체 해제했습니다. 참고로 아래 항목이 목록에 있습니다.\n\n", "Cleared all. For reference, the items below are in the list.\n\n")) + sb.ToString();
    }

    void SyncSelectAll()
    {
        int can = 0, on = 0;
        foreach (ListViewItem it in list.Items) { Row r = it.Tag as Row; if (r == null || !Backend.InSelectAll(r)) continue; can++; if (it.Checked) on++; }
        syncing = true;
        selectAll.Checked = can > 0 && on == can;
        syncing = false;
    }

    public void Fill(List<Row> all)
    {
        List<Row> rows = new List<Row>();
        List<Row> alts = new List<Row>();
        foreach (Row r in all) { if (r.IsAlt) alts.Add(r); else rows.Add(r); }
        FillAlts(alts);
        filling = true;
        list.BeginUpdate();
        list.Items.Clear();
        foreach (Row r in rows)
        {
            ListViewItem it = new ListViewItem(ListCells(r));
            it.ToolTipText = Backend.Explain(r);
            it.Tag = r;
            if (!r.Checkable) it.ForeColor = SystemColors.GrayText;
            list.Items.Add(it);
            it.Checked = r.DefaultChecked;
        }
        list.EndUpdate();
        FitColumns(list, rows.Count > 0, true);
        filling = false;
        SyncSelectAll();
    }

    // The audience changed: refresh the 기관 사용 and 안내 cells of the programs to review, keeping the picks.
    void ApplyAudience()
    {
        list.BeginUpdate();
        foreach (ListViewItem it in list.Items)
        {
            Row r = it.Tag as Row;
            if (r == null || !r.IsExtra) continue;
            Backend.ApplyAudience(r);
            it.SubItems[4].Text = r.Use; it.SubItems[8].Text = r.Advice; it.ToolTipText = Backend.Explain(r);
        }
        list.EndUpdate();
        // Paid programs leave 전체 선택 for this audience: keep the box in step.
        SyncSelectAll();
    }

    void FillAlts(List<Row> alts) { FillAlts(alts, false); }

    // keepAll: keep every pick (a relabel); else keep picks only while altOn is checked (a new scan).
    void FillAlts(List<Row> alts, bool keepAll)
    {
        bool keep = keepAll || altOn.Checked;
        List<string> picked = new List<string>();
        foreach (ListViewItem it in altList.Items) { Row o = it.Tag as Row; if (it.Checked && o != null) picked.Add(o.Token); }
        filling = true;
        altList.BeginUpdate();
        altList.Items.Clear(); altList.Groups.Clear();
        Dictionary<string, ListViewGroup> groups = new Dictionary<string, ListViewGroup>();
        foreach (Row r in alts)
        {
            ListViewGroup g;
            if (!groups.TryGetValue(r.AltFor, out g))
            {
                g = new ListViewGroup(r.AltFor, Backend.GroupHeader(r.AltFor));
                altList.Groups.Add(g); groups[r.AltFor] = g;
            }
            ListViewItem it = new ListViewItem(AltCells(r), g);
            it.ToolTipText = Backend.Explain(r);
            it.Tag = r;
            if (!r.Checkable) it.ForeColor = SystemColors.GrayText;
            altList.Items.Add(it);
            it.Checked = keep && r.Checkable && picked.Contains(r.Token);
        }
        altList.EndUpdate();
        FitColumns(altList, alts.Count > 0, false);
        filling = false;
    }

    // Alternatives to install: only while the "제거 후 추천 프로그램 설치" box is checked.
    public List<Row> AltChecked()
    {
        List<Row> rows = new List<Row>();
        if (!altOn.Checked) return rows;
        foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (it.Checked && r != null) rows.Add(r); }
        return rows;
    }

    public ListView.ListViewItemCollection AltItems() { return altList.Items; }
    public void SetAudienceForTest(int i) { audienceBox.SelectedIndex = i; }
    public bool SelectAllForTest(bool on) { if (selectAll.Checked == on) selectAll.Checked = !on; selectAll.Checked = on; return selectAll.Checked; }

    // Every fixed text of the window, for the self-test of the English mode.
    public string UiTextsForTest()
    {
        List<string> t = new List<string>();
        t.Add(Text);
        foreach (Control c in new Control[] { selectAll, removeButton, stopButton, rescanButton, audienceLabel, altOn, saveButton, logsButton, fontButton, versionButton, altInstallButton, altHint, status }) t.Add(c.Text);
        foreach (object o in audienceBox.Items) t.Add(Convert.ToString(o));
        foreach (ColumnHeader h in list.Columns) t.Add(h.Text);
        foreach (ColumnHeader h in altList.Columns) t.Add(h.Text);
        foreach (TabPage p in tabs.TabPages) t.Add(p.Text);
        foreach (Control c in new Control[] { removeButton, rescanButton, saveButton, logsButton, stopButton, altOn, audienceBox, fontButton, versionButton, altInstallButton }) t.Add(tips.GetToolTip(c));
        return string.Join("|", t.ToArray()).Replace("\n", " / ");
    }
    public void PickAltForTest(string token) { altOn.Checked = true; foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (r != null && r.Token == token) it.Checked = true; } }

    // Called on the UI thread when a scan finishes (the window is still busy then).
    public void AfterScan(List<Row> all)
    {
        Fill(all);
        List<Row> rows = new List<Row>();
        foreach (Row r in all) if (!r.IsAlt) rows.Add(r);
        foundTarget = 0; foundCount = rows.Count;
        foreach (Row r in rows) if (r.DefaultChecked) foundTarget++;
        scanned = true;
        SetBusy(false, ScanStatus());
    }

    bool scanned;
    int foundCount, foundTarget;
    string ScanStatus() { return string.Format(L.T("{0}개 찾음, {1}개 선택됨. 고른 뒤 [제거]를 누르세요.", "{0} found, {1} selected. Pick, then press [Remove]."), foundCount, foundTarget); }

    public void BeginBusyForTest() { testMode = true; SetBusy(true, "test"); }

    public ListView.ListViewItemCollection Items() { return list.Items; }

    // Test hook: create the native windows as a shown window has them, so the list
    // sends the same notifications as on a real desktop.
    public void ForceHandles() { IntPtr a = Handle; IntPtr b = list.Handle; }

    public List<Row> Checked()
    {
        List<Row> rows = new List<Row>();
        foreach (ListViewItem it in list.Items) { Row r = it.Tag as Row; if (it.Checked && r != null) rows.Add(r); }
        return rows;
    }

    void StartScan() { StartScan(null); }

    // after: the result of the run before, written again as the last line once the search is over.
    void StartScan(string after)
    {
        SetBusy(true, L.T("점검할 프로그램을 찾는 중...", "Looking for programs to review..."));
        Thread t = new Thread(delegate() {
            try
            {
                List<Row> rows = backend.Scan(Log);
                BeginInvoke(new Action(delegate { AfterScan(rows); if (after != null) Log(after); }));
            }
            catch (Exception e)
            {
                BeginInvoke(new Action(delegate { SetBusy(false, L.T("검색 실패: ", "Scan failed: ") + e.Message); if (after != null) Log(after); }));
            }
        });
        t.IsBackground = true;
        t.Start();
    }

    void DoRemove()
    {
        List<Row> sel = Checked();
        sel.AddRange(AltChecked());
        if (sel.Count == 0) { MessageBox.Show(this, L.T("제거하거나 설치할 항목을 고르세요.", "Pick the items to remove or install."), Text); return; }
        bool openOnly = false, antivirus = false;
        List<string> tokens = new List<string>();
        foreach (Row r in sel)
        {
            if (!tokens.Contains(r.Token)) tokens.Add(r.Token);
            if (r.OpenOnly) openOnly = true;
            if (r.Antivirus) antivirus = true;
        }
        MessageBoxIcon icon = antivirus ? MessageBoxIcon.Warning : MessageBoxIcon.Question;
        if (MessageBox.Show(this, ConfirmText(sel), Text, MessageBoxButtons.YesNo, icon) != DialogResult.Yes) return;

        removing = true; stopAsked = false;
        SetBusy(true, L.T("제거하는 중... 제거 창이 뜨면 안내를 따르세요.", "Removing... If an uninstall window appears, follow it."));
        logBox.Reset();
        Thread t = new Thread(delegate() {
            string done;
            try
            {
                int rc = backend.Remove(tokens, Log);
                done = rc == 0 ? L.T("완료: 선택한 항목을 모두 처리했습니다.", "Done: every selected item was handled.")
                     : rc == 3010 ? L.T("완료: 재부팅하면 사용 중이던 파일까지 정리됩니다.", "Done: restart to clean up the files that were in use.")
                     : stopAsked ? L.T("중단했습니다. 지운 것과 남은 것은 아래 기록에 있습니다.", "Stopped. What was removed and what is left is in the log below.")
                     : L.T("일부가 남았거나 실패했습니다. 아래 기록을 확인하고 다시 시도하세요.", "Some items are left or failed. Check the log below and try again.");
                if (openOnly && rc != 1) done += L.T(" 알약 등은 열린 제거 창에서 직접 마치세요.", " Finish ALYac and the others in their open uninstall windows.");
            }
            catch (Exception e)
            {
                done = L.T("제거 실패: ", "Removal failed: ") + e.Message;
            }
            try
            {
                BeginInvoke(new Action(delegate {
                    SetBusy(false, done);
                    StartScanAfter(done);
                }));
            }
            catch (InvalidOperationException) { }
        });
        t.IsBackground = true;
        t.Start();
    }

    // The question asked before a removal.
    public string ConfirmText(List<Row> sel)
    {
        int auto = 0, ui = 0, open = 0, quiet = 0; bool antivirus = false;
        List<Row> alts = new List<Row>();
        foreach (Row r in sel)
        {
            if (r.IsAlt) { alts.Add(r); continue; }
            if (r.Antivirus) antivirus = true;
            if (r.OpenOnly) open++;
            else if (r.Token.StartsWith("P:")) auto++; else if (r.Quiet) quiet++; else ui++;
        }
        StringBuilder msg = new StringBuilder();
        int removeCount = sel.Count - alts.Count;
        if (removeCount > 0) msg.AppendFormat(L.T("선택한 {0}개를 제거합니다.\n\n", "{0} selected items will be removed.\n\n"), removeCount);
        if (auto > 0) msg.AppendFormat(L.T("- 이스트소프트 제품 {0}개: 자동으로 조용히 지우고 남은 파일까지 정리합니다.\n", "- {0} ESTsoft products: removed silently, leftovers included.\n"), auto);
        if (quiet > 0) msg.AppendFormat(L.T("- 다른 회사 프로그램 {0}개: 그 프로그램의 제거 도구로 조용히 지웁니다(남은 설정은 그대로 둡니다). 안 되면 제거 창을 엽니다.\n",
                                            "- {0} programs of other makers: removed silently with their own uninstaller (their settings stay). If that fails, the uninstall window opens.\n"), quiet);
        if (ui > 0) msg.AppendFormat(L.T("- 그 밖의 프로그램 {0}개: 프로그램마다 제거 창이 하나씩 뜹니다. 창의 안내를 따라 마치면 다음 창이 뜹니다.\n",
                                         "- {0} other programs: one uninstall window opens for each. Finish it, and the next one opens.\n"), ui);
        if (open > 0) msg.AppendFormat(L.T("- 알약 등 {0}개: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 창의 안내에 따라 직접 마치세요.\n",
                                           "- {0} items such as ALYac: after everything else, only their uninstall window opens. You finish it.\n"), open);
        if (antivirus) msg.Append(L.T("\n알약(백신)을 지우면 Windows 보안(Defender)이 대신 켜집니다.\n", "\nIf antivirus is removed, Windows Security (Defender) takes over.\n"));
        if (alts.Count > 0)
        {
            msg.AppendFormat(L.T("\n추천 프로그램 {0}개를 공식 사이트에서 받아 설치합니다(지우기 전에 먼저 받아 확인합니다).\n",
                                 "\n{0} recommended programs are downloaded from their official sites and installed (downloaded and checked before anything is removed).\n"), alts.Count);
            foreach (Row a in alts)
                msg.AppendFormat("- {0} ({1}): {2}{3}\n", a.Name, a.Purpose, a.Host == "" ? L.T("Windows에 들어 있음", "part of Windows") : a.Host + (a.SizeMB > 0 ? string.Format(L.T(", 약 {0} MB", ", about {0} MB"), a.SizeMB) : ""),
                                 a.StateCode == "Installed" && a.Checkable ? L.T(" (이미 설치됨: 최신 판이면 건너뛰고, 아니면 업데이트)", " (installed: skipped when current, otherwise updated)") : "");
        }
        msg.Append(L.T("\n진행 중에는 [중단]으로 멈출 수 있습니다(지금 하던 항목까지는 마칩니다).\n계속할까요?", "\n[Stop] stops it on the way (the current item is finished).\nContinue?"));
        return msg.ToString();
    }

    void DoSaveLog()
    {
        SetBusy(true, L.T("로그를 저장하는 중... PC 정보와 설치된 프로그램을 모읍니다.", "Saving the log... Collecting the PC information and the installed programs."));
        Thread t = new Thread(delegate() {
            string done;
            try { done = L.T("로그를 저장했습니다: ", "Log saved: ") + backend.SaveLog(); }
            catch (Exception e) { done = L.T("로그를 저장하지 못했습니다: ", "The log could not be saved: ") + e.Message; }
            try { BeginInvoke(new Action(delegate { SetBusy(false, done); Log(done); })); }
            catch (InvalidOperationException) { }
        });
        t.IsBackground = true;
        t.Start();
    }

    // Install the picked alternatives without removing anything.
    void DoInstallAlts()
    {
        List<Row> alts = new List<Row>();
        foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (it.Checked && r != null) alts.Add(r); }
        if (alts.Count == 0) { MessageBox.Show(this, L.T("설치할 프로그램을 아래 목록에서 고르세요.", "Pick the programs to install in the list below."), Text); return; }
        if (MessageBox.Show(this, ConfirmText(alts), Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
        List<string> tokens = new List<string>();
        foreach (Row r in alts) tokens.Add(r.Token);
        removing = true; stopAsked = false;
        SetBusy(true, L.T("추천 프로그램을 설치하는 중...", "Installing the recommended programs..."));
        logBox.Reset();
        Thread t = new Thread(delegate() {
            string done;
            try
            {
                int rc = backend.Remove(tokens, Log, false);
                done = rc == 0 || rc == 3010 ? L.T("완료: 고른 프로그램을 설치했습니다.", "Done: the picked programs are installed.")
                     : stopAsked ? L.T("중단했습니다. 아래 기록을 확인하세요.", "Stopped. Check the log below.")
                     : L.T("설치하지 못한 것이 있습니다. 아래 기록을 확인하세요.", "Some programs were not installed. Check the log below.");
            }
            catch (Exception e) { done = L.T("설치 실패: ", "Install failed: ") + e.Message; }
            try { BeginInvoke(new Action(delegate { SetBusy(false, done); StartScanAfter(done); })); }
            catch (InvalidOperationException) { }
        });
        t.IsBackground = true;
        t.Start();
    }

    // Ask GitHub for the newest release; say whether this copy is current, else offer the link.
    void CheckVersion()
    {
        versionButton.Enabled = false;
        Version current = Assembly.GetExecutingAssembly().GetName().Version;
        Thread t = new Thread(delegate() {
            string tag = null, err = null;
            try { tag = Backend.LatestTag(); } catch (Exception e) { err = e.Message; }
            try
            {
                BeginInvoke(new Action(delegate {
                    versionButton.Enabled = true;
                    string mine = current.Major + "." + current.Minor + "." + Math.Max(0, current.Build);
                    if (err != null) { ShowLink(string.Format(L.T("최신 판을 확인하지 못했습니다 ({0}).\n지금 판: {1}\n릴리스 페이지에서 직접 확인하세요.", "Could not check the latest version ({0}).\nThis version: {1}\nCheck the releases page yourself."), err, mine), Backend.ReleasesUrl); return; }
                    int c = Backend.CompareToCurrent(tag, current);
                    if (c <= 0 && c != -2) MessageBox.Show(this, string.Format(L.T("최신 판입니다 (지금 판 {0}, 최신 릴리스 {1}).", "This is the latest version (this version {0}, latest release {1})."), mine, tag), Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    else ShowLink(string.Format(L.T("새 판이 있습니다: {0} (지금 판 {1}).\n아래 링크에서 받으세요.", "A new version is out: {0} (this version {1}).\nDownload it from the link below."), tag, mine), "https://github.com/" + Backend.Repo + "/releases/tag/" + tag);
                }));
            }
            catch (InvalidOperationException) { }
        });
        t.IsBackground = true;
        t.Start();
    }

    // A small dialog with a selectable link: open it in the browser, or copy it.
    void ShowLink(string message, string url)
    {
        using (Form d = new Form())
        {
            d.Text = Text; d.Font = Font; d.FormBorderStyle = FormBorderStyle.FixedDialog; d.MinimizeBox = d.MaximizeBox = false;
            d.StartPosition = FormStartPosition.CenterParent; d.AutoSize = true; d.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            d.Padding = new Padding(10);
            FlowLayoutPanel f = new FlowLayoutPanel(); f.FlowDirection = FlowDirection.TopDown; f.AutoSize = true; f.WrapContents = false;
            Label m = new Label(); m.Text = message; m.AutoSize = true; m.MaximumSize = new Size(460, 0);
            TextBox box = new TextBox(); box.Text = url; box.ReadOnly = true; box.Width = 460;
            FlowLayoutPanel b = new FlowLayoutPanel(); b.AutoSize = true; b.WrapContents = false;
            Button open = new Button(); open.Text = L.T("웹 브라우저로 열기", "Open in the browser"); open.AutoSize = true;
            Button copy = new Button(); copy.Text = L.T("링크 복사", "Copy the link"); copy.AutoSize = true;
            Button close = new Button(); close.Text = L.T("닫기", "Close"); close.AutoSize = true; close.DialogResult = DialogResult.Cancel;
            open.Click += delegate { try { Process.Start(url); } catch { } d.Close(); };
            copy.Click += delegate { try { Clipboard.SetText(url); copy.Text = L.T("복사했습니다", "Copied"); } catch { } };
            b.Controls.AddRange(new Control[] { open, copy, close });
            f.Controls.AddRange(new Control[] { m, box, b });
            d.Controls.Add(f); d.CancelButton = close; d.AcceptButton = open;
            d.ShowDialog(this);
        }
    }

    void StartScanAfter(string done)
    {
        Log(done);
        StartScan(done);
    }
}

static class Program
{
    static string excFile;

    [STAThread]
    static int Main(string[] args)
    {
        Backend b = null;
        // Exceptions raised inside window callbacks: write them down and carry on,
        // never leave a hidden test waiting on the default .NET error dialog.
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
        Application.ThreadException += delegate(object s, ThreadExceptionEventArgs e) {
            string text = "exception|" + e.Exception.ToString().Replace("\r\n", " / ");
            try
            {
                if (excFile != null) File.AppendAllText(excFile, text + Environment.NewLine, new UTF8Encoding(false));
                else if (b != null) b.Record("S|" + DateTime.Now.ToString("HH:mm:ss") + " " + text.Replace("\n", " / "));
            }
            catch { }
            if (excFile == null) MessageBox.Show(L.T("오류가 났습니다. 자세한 내용은 [로그 저장]으로 저장할 수 있습니다.\n\n", "An error occurred. [Save log] saves the details.\n\n") + e.Exception.Message, "eggcleaner");
        };
        try
        {
            b = new Backend();
            if (args.Length >= 2 && args[0].StartsWith("--selftest")) excFile = args[args.Length - 1] + ".exc";
            if (args.Length == 2 && (args[0] == "--selftest" || args[0] == "--selftest-remove"))
                return SelfTest(b, args[0] == "--selftest-remove", args[1], null);
            if (args.Length == 3 && args[0] == "--selftest-json")
                return SelfTest(b, false, args[2], args[1]);
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            L.En = LoadLanguage();
            Application.Run(new MainForm(b));
            return 0;
        }
        catch (Exception e)
        {
            if (args.Length == 0) MessageBox.Show("eggcleaner: " + e.Message, "eggcleaner");
            return 2;
        }
        finally
        {
            if (b != null) b.Cleanup();
        }
    }

    const string LangKey = @"Software\eggcleaner";
    const string OldLangKey = @"Software\egg_cleaner"; // until 0.5.3: still read, removed at the next save

    // The language last picked on this PC; else English unless Windows itself is in Korean.
    static bool LoadLanguage()
    {
        try
        {
            foreach (string key in new string[] { LangKey, OldLangKey })
                using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(key))
                {
                    string v = k != null ? Convert.ToString(k.GetValue("Lang", "")) : "";
                    if (v == "en") return true;
                    if (v == "ko") return false;
                }
        }
        catch { }
        return System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName != "ko";
    }

    public static void SaveLanguage(bool en)
    {
        try { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(LangKey)) { k.SetValue("Lang", en ? "en" : "ko"); } }
        catch { }
        try { Microsoft.Win32.Registry.CurrentUser.DeleteSubKey(OldLangKey, false); } catch { }
    }

    static void Dump(List<string> outLines, string title, MainForm f)
    {
        outLines.Add(title);
        foreach (ListViewItem it in f.Items())
        {
            Row r = it.Tag as Row;
            if (r == null) continue;
            outLines.Add(string.Format("row|{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}", r.Class, r.Name, it.Checked ? "checked" : "-", r.Checkable ? "checkable" : "locked", r.Token, r.Notice, r.InstallDate, r.State, r.Use));
        }
        foreach (ListViewItem it in f.AltItems())
        {
            Row r = it.Tag as Row;
            if (r == null) continue;
            outLines.Add(string.Format("alt|{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}", it.Group != null ? it.Group.Header : "", r.Name, r.Purpose, it.Checked ? "checked" : "-", r.Checkable ? "checkable" : "locked", r.Token, r.State, r.Use));
        }
    }

    static int SelfTest(Backend b, bool remove, string outFile, string jsonFile)
    {
        List<string> o = new List<string>();
        try
        {
            SelfTestBody(b, remove, jsonFile, o);
        }
        catch (Exception e)
        {
            // A hidden test reports, never shows a dialog.
            o.Add("exception|" + e.ToString().Replace("\r\n", " / "));
            File.WriteAllLines(outFile, o.ToArray(), new UTF8Encoding(false));
            return 3;
        }
        File.WriteAllLines(outFile, o.ToArray(), new UTF8Encoding(false));
        return 0;
    }

    static void SelfTestBody(Backend b, bool remove, string jsonFile, List<string> o)
    {
        using (MainForm f = new MainForm(b))
        {
            f.ForceHandles();
            f.BeginBusyForTest();
            f.AfterScan(jsonFile != null ? Backend.ParseRows(File.ReadAllText(jsonFile, Encoding.UTF8)) : b.Scan(delegate(string line) { lock (o) o.Add("find|" + line); }));
            Dump(o, "scan", f);
            o.Add("notice-all-on|" + f.AllNotice(true).Replace("\n", " / "));
            o.Add("notice-all-off|" + f.AllNotice(false).Replace("\n", " / "));
            o.Add("icon|" + new Icon(f.Icon, 16, 16).Width + "|" + f.Icon.Equals(new Form().Icon));
            o.Add("logbox|" + LogBox.Check());
            o.Add("logdir|" + Backend.FindLogDir());
            List<Row> all = new List<Row>();
            foreach (ListViewItem it in f.Items())
            {
                Row r = it.Tag as Row;
                if (r == null) continue;
                o.Add("tip|" + r.Name + "|" + Backend.Explain(r).Replace("\n", " / "));
                if (r.Checkable) all.Add(r);
            }
            o.Add("confirm|" + f.ConfirmText(all).Replace("\n", " / "));
            foreach (ListViewItem it in f.AltItems())
            {
                Row r = it.Tag as Row;
                if (r != null) o.Add("tip|" + r.Name + "|" + Backend.Explain(r).Replace("\n", " / "));
            }
            // One pick per purpose: choosing 7-Zip after Bandizip leaves only 7-Zip.
            f.PickAltForTest("A:Bandizip"); f.PickAltForTest("A:SevenZip"); f.PickAltForTest("A:AIMP");
            List<string> picked = new List<string>();
            foreach (Row r in f.AltChecked()) picked.Add(r.Token);
            o.Add("altpick|" + string.Join(",", picked.ToArray()));
            Version cur = new Version(0, 3, 0, 0);
            o.Add("ver|" + Backend.CompareToCurrent("v0.2.0", cur) + "|" + Backend.CompareToCurrent("v0.3.0", cur) + "|" + Backend.CompareToCurrent("v1.0.0", cur) + "|" + Backend.CompareToCurrent("latest", cur));
            List<Row> withAlts = new List<Row>(all); withAlts.AddRange(f.AltChecked());
            o.Add("confirm-alt|" + f.ConfirmText(withAlts).Replace("\n", " / "));
            // The audience setting changes the use and advice cells of the programs to review, not the picks.
            for (int a = 0; a < 3; a++)
            {
                f.SetAudienceForTest(a);
                foreach (ListViewItem it in f.Items())
                {
                    Row r = it.Tag as Row;
                    if (r != null && r.IsExtra) o.Add(string.Format("aud|{0}|{1}|{2}|{3}|{4}|{5}", a, r.Name, it.SubItems[4].Text, it.SubItems[8].Text, it.Checked ? "checked" : "-", r.Class));
                }
            }
            f.SetAudienceForTest(0);
            // English mode: every text the tool writes is English; registry names and publishers are the PC's own.
            List<string> raw = new List<string>();
            foreach (ListViewItem it in f.Items()) { Row r = it.Tag as Row; if (r == null) continue; if (r.Cls != "Leftover" && r.Cls != "Shared") raw.Add(r.Name); if (r.Publisher != "") raw.Add(r.Publisher); }
            raw.Sort(delegate(string x, string y) { return y.Length.CompareTo(x.Length); });
            Func<string, string> strip = delegate(string t) { foreach (string n in raw) if (n != "") t = t.Replace(n, "<name>"); return t.Replace("\n", " / "); };
            f.SetLanguage(true);
            o.Add("en-ui|" + f.UiTextsForTest());
            foreach (ListViewItem it in f.Items())
            {
                Row r = it.Tag as Row;
                if (r == null) continue;
                o.Add(strip(string.Format("en-row|{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}", r.Class, it.SubItems[0].Text, r.State, r.Use, r.Method, r.Advice, r.Notice, it.Checked ? "checked" : "-")));
                o.Add(strip("en-tip|" + Backend.Explain(r)));
            }
            foreach (ListViewItem it in f.AltItems())
            {
                Row r = it.Tag as Row;
                if (r == null) continue;
                o.Add(string.Format("en-alt|{0}|{1}|{2}|{3}|{4}|{5}", it.Group != null ? it.Group.Header : "", r.Name, r.Purpose, r.Use, r.State, r.Note));
                o.Add(strip("en-tip|" + Backend.Explain(r)));
            }
            o.Add(strip("en-confirm|" + f.ConfirmText(withAlts)));
            o.Add(strip("en-notice-all-on|" + f.AllNotice(true)));
            for (int a = 0; a < 3; a++)
            {
                f.SetAudienceForTest(a);
                foreach (ListViewItem it in f.Items())
                {
                    Row r = it.Tag as Row;
                    if (r != null && r.IsExtra) o.Add(strip(string.Format("en-aud|{0}|{1}|{2}|{3}|{4}", a, it.SubItems[0].Text, it.SubItems[4].Text, it.SubItems[8].Text, r.Class)));
                }
            }
            f.SetAudienceForTest(0);
            f.SetLanguage(false);
            o.Add("ko-back|" + f.UiTextsForTest());
            // 전체 선택 leaves paid programs out; the picks made before are restored after.
            List<string> before = new List<string>();
            foreach (ListViewItem it in f.Items()) if (it.Checked) before.Add(((Row)it.Tag).Token);
            f.SelectAllForTest(true);
            foreach (ListViewItem it in f.Items()) { Row r = it.Tag as Row; if (r != null && r.Checkable) o.Add(string.Format("all|{0}|{1}|{2}", r.Name, r.Use, it.Checked ? "checked" : "-")); }
            f.SelectAllForTest(false);
            // A paid program picked by hand stays picked when 전체 선택 is pressed.
            foreach (ListViewItem it in f.Items()) { Row r = it.Tag as Row; if (r != null && r.Checkable && !Backend.InSelectAll(r)) it.Checked = true; }
            f.SelectAllForTest(true);
            foreach (ListViewItem it in f.Items()) { Row r = it.Tag as Row; if (r != null && r.Checkable) o.Add(string.Format("all2|{0}|{1}|{2}", r.Name, r.Use, it.Checked ? "checked" : "-")); }
            f.SelectAllForTest(false);
            foreach (ListViewItem it in f.Items()) it.Checked = before.Contains(((Row)it.Tag).Token);
            string longText = "완료: 재부팅하면 사용 중이던 파일까지 정리됩니다. 알약 등은 열린 제거 창에서 직접 마치세요.";
            o.Add("status-wide|" + f.StatusCheck(900, "완료: 선택한 항목을 모두 지웠습니다."));
            o.Add("status-narrow|" + f.StatusCheck(320, longText));
            if (remove)
            {
                List<string> tokens = new List<string>();
                foreach (Row r in f.Checked()) if (!tokens.Contains(r.Token)) tokens.Add(r.Token);
                int rc = b.Remove(tokens, delegate(string line) { o.Add("log|" + line); });
                o.Add("remove-exit|" + rc);
                o.Add("unsaved|" + b.NewestLog());
                o.Add("saved|" + b.SaveLog());
                o.Add("logfile|" + b.NewestLog());
                f.BeginBusyForTest();
                f.AfterScan(b.Scan(null));
                Dump(o, "after", f);
            }
        }
    }
}
