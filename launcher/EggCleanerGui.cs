// EggCleaner.exe - Windows GUI for egg_cleaner.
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

[assembly: AssemblyTitle("ALTools Cleaner (egg_cleaner)")]
[assembly: AssemblyDescription("Tidy up ESTsoft ALTools and its leftovers for a clean reinstall or removal")]
[assembly: AssemblyProduct("egg_cleaner")]
[assembly: AssemblyVersion("0.4.0.0")]
[assembly: AssemblyFileVersion("0.4.0.0")]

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
}

class Backend
{
    public string Dir, Script, LogFile;
    FileStream lockFile;

    public Backend()
    {
        // Folders left by a run that was killed (its cleanup never ran). A live window keeps
        // its "lock" file open, so its folder cannot be taken from under it.
        try
        {
            foreach (string old in Directory.GetDirectories(Path.GetTempPath(), "egg_cleaner_*"))
            {
                if (Directory.GetLastWriteTimeUtc(old) >= DateTime.UtcNow.AddHours(-1)) continue;
                string lk = Path.Combine(old, "lock");
                try { if (File.Exists(lk)) File.Delete(lk); } catch { continue; }
                try { Directory.Delete(old, true); } catch { }
            }
        }
        catch { }
        Dir = Path.Combine(Path.GetTempPath(), "egg_cleaner_" + Guid.NewGuid().ToString("N"));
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
        // One log file right beside the exe; Documents when that folder is read-only.
        LogFile = Path.Combine(Path.GetDirectoryName(asm.Location), "egg_cleaner.log");
        try { using (FileStream f = new FileStream(LogFile, FileMode.Append, FileAccess.Write)) { } }
        catch { LogFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "egg_cleaner.log"); }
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
        a.Add("-Mode"); a.Add("List"); a.Add("-JsonOut"); a.Add(json); a.Add("-LogDir"); a.Add(Path.Combine(Dir, "logs"));
        int rc = Run(a, null);
        if (rc != 0 || !File.Exists(json)) throw new InvalidOperationException("검색에 실패했습니다 (코드 " + rc + ")");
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

    static List<Row> MakeRows(List<Dictionary<string, object>> items)
    {
        List<Row> rows = new List<Row>();
        Dictionary<string, bool> productHasProgram = new Dictionary<string, bool>();
        Dictionary<string, int> leftovers = new Dictionary<string, int>();
        Dictionary<string, string> labels = new Dictionary<string, string>();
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
                a.IsAlt = true; a.Token = "A:" + S(d, "KeyPath"); a.Name = S(d, "Name"); a.AltFor = prod;
                a.Purpose = S(d, "Purpose"); a.Note = S(d, "Note"); a.Host = S(d, "Host");
                int mb; int.TryParse(S(d, "SizeMB"), out mb); a.SizeMB = mb;
                a.Use = S(d, "InstitutionUse") == "Free" ? "무료" : S(d, "InstitutionUse");
                string have = S(d, "InstalledVersion");
                a.State = S(d, "State") == "Installed" ? (have != "" && have != "?" ? "설치됨 " + have : "설치됨") : "";
                // An installed alternative can still be picked: it is updated when a newer version exists.
                a.Checkable = a.State == "" || have != ""; a.DefaultChecked = false; a.Class = "대안"; a.Method = "자동 설치";
                a.Version = have;
                if (S(d, "KeyPath") == "SnipGuide") { a.Checkable = false; a.State = "안내"; a.Method = "안내"; a.Guide = S(d, "Location"); }
                a.Version = ""; a.Publisher = "";
                rows.Add(a);
                continue;
            }
            if (cls == "Target" && prod == "ALToolsShared" && S(d, "SharedFree") == "True") sharedFree++;
            if (cls == "Target" && prod != "" && prod != "ALToolsShared")
            {
                labels[prod] = S(d, "ProductLabel");
                if (S(d, "FreeForBusiness") == "True") free[prod] = true;
                if (S(d, "InstitutionUse") != "") use[prod] = UseText(S(d, "InstitutionUse"));
                if (kind == "Program") productHasProgram[prod] = true;
                else { int n; leftovers.TryGetValue(prod, out n); leftovers[prod] = n + 1; }
            }
            if (kind != "Program") continue;
            Row r = new Row();
            r.Name = S(d, "Name"); r.Version = S(d, "Version"); r.Publisher = S(d, "Publisher");
            bool can = S(d, "CanUninstall") == "True";
            if (S(d, "FreeForBusiness") == "True") r.Notice = FreeNote;
            if (S(d, "Antivirus") == "True") { r.Notice = AvNote; r.Antivirus = true; }
            r.OpenOnly = S(d, "OpenOnly") == "True";
            r.Advice = S(d, "Note");
            r.InstallDate = S(d, "InstallDate"); r.DateFrom = S(d, "InstallDateFrom");
            r.State = StateText(S(d, "State")); r.Use = UseText(S(d, "InstitutionUse"));
            r.Vendor = S(d, "Vendor");
            if (cls == "Extra")
            {
                r.IsExtra = true; r.Source = S(d, "Source"); r.Checked = S(d, "Checked"); r.Quiet = S(d, "Quiet") == "True";
                r.UseBy = new string[] { S(d, "UseCompany"), S(d, "UseGovernment"), S(d, "UseSchool") };
                r.AdviceBy = new string[] { S(d, "AdviceCompany"), S(d, "AdviceGovernment"), S(d, "AdviceSchool") };
                ApplyAudience(r);
            }
            if (cls == "Target")
            {
                r.Token = "P:" + prod; r.Class = "이스트소프트"; r.Method = "자동";
                r.Checkable = true; r.DefaultChecked = true;
            }
            else
            {
                r.Token = "K:" + S(d, "KeyPath");
                if (cls == "Protected") r.Class = "이스트시큐리티";
                else if (cls == "Extra") r.Class = r.Vendor != "" ? r.Vendor : "기타";
                else if (cls == "Unlisted") r.Class = "이스트소프트";
                else r.Class = "의심";
                r.Method = !can ? "없음" : r.OpenOnly ? "제거 창 열기" : r.Quiet ? "자동" : "제거 창";
                r.Checkable = can; r.DefaultChecked = false;
            }
            rows.Add(r);
        }
        foreach (KeyValuePair<string, int> kv in leftovers)
        {
            if (productHasProgram.ContainsKey(kv.Key)) continue;
            Row r = new Row();
            string label = labels.ContainsKey(kv.Key) && labels[kv.Key] != "" ? labels[kv.Key] : kv.Key;
            r.Token = "P:" + kv.Key; r.Name = label + " (남은 파일 " + kv.Value + "개)";
            r.Version = ""; r.Publisher = ""; r.Class = "이스트소프트 남은 파일"; r.Method = "자동";
            r.Checkable = true; r.DefaultChecked = true;
            if (free.ContainsKey(kv.Key)) r.Notice = FreeNote;
            r.State = "남은 파일";
            if (use.ContainsKey(kv.Key)) r.Use = use[kv.Key];
            rows.Add(r);
        }
        // Shared ALTools parts left after everything else went (for example once the user
        // finished ALYac's own uninstaller): one row, so they can still be cleaned.
        if (sharedFree > 0)
        {
            Row r = new Row();
            r.Token = "P:ALToolsShared"; r.Name = "알툴즈 공용 부분 (남은 파일 " + sharedFree + "개)";
            r.Version = ""; r.Publisher = ""; r.Class = "이스트소프트 남은 파일"; r.Method = "자동";
            r.Checkable = true; r.DefaultChecked = true; r.State = "남은 파일"; r.Use = "설치 도구";
            rows.Add(r);
        }
        rows.Sort(delegate(Row x, Row y) {
            int c = Rank(x).CompareTo(Rank(y));
            return c != 0 ? c : string.Compare(x.Name, y.Name, StringComparison.CurrentCulture);
        });
        return rows;
    }

    // Where the PC is used: 0 회사, 1 공공기관, 2 학교 (the setting at the top of the window).
    public static int Audience = 0;
    public static readonly string[] AudienceNames = new string[] { "회사", "공공기관", "학교" };

    public static void ApplyAudience(Row r)
    {
        if (!r.IsExtra) return;
        r.Use = UseText(r.UseBy[Audience]); r.Advice = r.AdviceBy[Audience];
    }

    public static string UseText(string v)
    {
        switch (v)
        {
            case "Paid": return "유료 (확인)";
            case "Licensed": return "라이선스 필요";
            case "Free": return "무료";
            case "Tool": return "설치 도구";
            case "Remove": return "삭제 대상";
            case "Check": return "확인 필요";
            default: return "-";
        }
    }

    public static string StateText(string v)
    {
        switch (v)
        {
            case "Running": return "실행 중";
            case "Missing": return "흔적만";
            case "Installed": return "설치됨";
            default: return "";
        }
    }

    public const string FreeNote = "학교·기관 무료";
    public const string AvNote = "백신";

    // Full explanation of a row, shown when the pointer rests on it.
    public static string Explain(Row r)
    {
        if (r.IsAlt)
        {
            StringBuilder ab = new StringBuilder(r.Name + " - " + r.Purpose);
            if (r.AltFor != "") ab.Append("\n" + ForLabel(r.AltFor) + " 대신 쓸 수 있습니다.");
            if (r.Host != "") ab.Append("\n공식 출처 " + r.Host + "에서 최신 판을 받아 조용히 설치합니다" + (r.SizeMB > 0 ? " (약 " + r.SizeMB + " MB)." : "."));
            else ab.Append("\nWindows에 들어 있어 내려받지 않습니다.");
            if (r.Use == "무료") ab.Append("\n기관 사용: 회사, 공공기관, 학교에서도 무료입니다.");
            if (r.Note != "") ab.Append("\n" + r.Note);
            if (r.State.StartsWith("설치됨") && r.Checkable) ab.Append("\n이미 설치되어 있습니다. 고르면 최신 판인지 확인하고, 오래되었으면 최신 판으로 업데이트합니다.");
            else if (r.State.StartsWith("설치됨")) ab.Append("\n이미 들어 있습니다.");
            if (r.Guide != "") ab.Append("\n두 번 누르면 안내(PDF)를 엽니다.");
            return ab.ToString();
        }
        StringBuilder sb = new StringBuilder(r.Name);
        if (r.Publisher != "") sb.Append(" (" + r.Publisher + ")");
        sb.Append("\n");
        if (r.Token.StartsWith("P:")) sb.Append("자동: 조용히 지우고 남은 폴더, 서비스, 바로 가기까지 정리합니다.");
        else if (r.Checkable && r.OpenOnly) sb.Append("제거 창 열기: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 직접 마치세요.");
        else if (r.Checkable && r.Quiet) sb.Append("자동: 그 프로그램의 제거 도구로 조용히 지웁니다. 안 되면 제거 창을 엽니다.");
        else if (r.Checkable) sb.Append("제거 창: 설치된 앱에서 [제거]를 누른 것과 같습니다.");
        else sb.Append("제거 정보가 없어 지울 수 없습니다.");
        if (r.InstallDate != "") sb.Append("\n설치일: " + r.InstallDate + (r.DateFrom == "folder" ? " (설치 폴더를 만든 날로 추정)" : ""));
        if (r.State == "실행 중") sb.Append("\n지금 실행 중입니다. 제거하면 먼저 닫힙니다.");
        else if (r.State == "흔적만") sb.Append("\n프로그램 파일은 없고 설치 정보만 남아 있습니다.");
        else if (r.State == "남은 파일") sb.Append("\n프로그램은 지워졌고 폴더 등 남은 파일만 있습니다.");
        if (r.IsExtra)
        {
            sb.Append("\n" + AudienceNames[Audience] + ": " + (r.Advice != "" ? r.Advice : "사용 조건을 확인하세요."));
            if (r.Source.StartsWith("https://")) sb.Append("\n근거: " + r.Source + (r.Checked != "" ? " (" + r.Checked + " 확인)" : ""));
        }
        else if (r.Use == "라이선스 필요") sb.Append("\n기관 사용: 회사, 공공기관, 학교에서는 라이선스가 필요합니다 (알툴즈 라이선스 정책).");
        else if (r.Use == "무료") sb.Append("\n기관 사용: 어디서나 무료입니다 (알툴즈 라이선스 정책).");
        else if (r.Use == "설치 도구") sb.Append("\n기관 사용: 알툴즈를 설치·업데이트하는 도구입니다.");
        else if (r.Use == "삭제 대상") sb.Append("\n기관 사용: 라이선스 정책에 무료로 나오지 않아 다른 알툴즈처럼 지웁니다.");
        if (r.Class == "의심") sb.Append("\n이름이 AL·알로 시작하는 다른 회사 프로그램입니다. 게시자를 확인하세요.");
        if (r.Antivirus) sb.Append("\n백신입니다. 지우면 Windows 보안(Defender)이 대신 켜집니다.");
        return sb.ToString();
    }

    public static string ForLabel(string key)
    {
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

    static int Rank(Row r)
    {
        if (r.Token.StartsWith("P:")) return r.Class == "이스트소프트" ? 0 : 1;
        if (r.Class == "이스트시큐리티") return 2;
        if (r.Class == "이스트소프트") return 3;
        if (r.IsExtra) return r.UseBy[Audience] == "Licensed" ? 4 : r.UseBy[Audience] == "Paid" ? 5 : 6;
        return 7;
    }

    public const string Repo = "rubidus-api/egg_cleaner";
    public static string ReleasesUrl { get { return "https://github.com/" + Repo + "/releases/latest"; } }

    // The newest release tag: GitHub redirects releases/latest to .../tag/<tag> (no API call, no token).
    public static string LatestTag()
    {
        ServicePointManager.SecurityProtocol = ServicePointManager.SecurityProtocol | (SecurityProtocolType)3072;
        HttpWebRequest r = (HttpWebRequest)WebRequest.Create(ReleasesUrl);
        r.Method = "HEAD"; r.AllowAutoRedirect = false; r.UserAgent = "egg_cleaner"; r.Timeout = 15000;
        using (HttpWebResponse resp = (HttpWebResponse)r.GetResponse())
        {
            string loc = resp.Headers["Location"] ?? "";
            int i = loc.LastIndexOf("/tag/");
            if (i < 0) throw new InvalidOperationException("릴리스 정보를 읽지 못했습니다");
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

    public int Remove(List<string> tokens, bool hostInfo, Action<string> onLine) { return Remove(tokens, hostInfo, onLine, true); }

    // includeShared = false: install alternatives only; the shared ALTools parts are never touched then.
    public int Remove(List<string> tokens, bool hostInfo, Action<string> onLine, bool includeShared)
    {
        try { if (File.Exists(CancelFile)) File.Delete(CancelFile); } catch { }
        string sel = Path.Combine(Dir, "select.txt");
        List<string> lines = new List<string>(tokens);
        if (includeShared) lines.Add("P:ALToolsShared");   // shared folders go only when nothing else needs them
        File.WriteAllLines(sel, lines.ToArray(), new UTF8Encoding(false));
        List<string> a = new List<string>();
        a.Add("-Mode"); a.Add("Remove"); a.Add("-Yes"); a.Add("-NoElevate");
        a.Add("-SelectFile"); a.Add(sel); a.Add("-LogDir"); a.Add(Path.Combine(Dir, "logs"));
        a.Add("-LogFile"); a.Add(LogFile);
        if (hostInfo) a.Add("-HostInfo");
        a.Add("-CancelFile"); a.Add(CancelFile);
        return Run(a, onLine);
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

class MainForm : Form
{
    readonly Backend backend;
    readonly CheckBox selectAll = new CheckBox();
    readonly Button removeButton = new Button();
    readonly Button rescanButton = new Button();
    readonly Button logsButton = new Button();
    readonly CheckBox hostInfo = new CheckBox();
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
    readonly TextBox logBox = new TextBox();
    readonly Label status = new Label();
    bool syncing, busy, filling, settingAll, testMode, removing, stopAsked;

    public MainForm(Backend b)
    {
        backend = b;
        Text = "알닦이 (egg_cleaner)";
        Font = new Font("Malgun Gothic", 9f);
        AutoScaleMode = AutoScaleMode.Dpi;
        Size = new Size(900, 560);
        MinimumSize = new Size(240, 200);
        StartPosition = FormStartPosition.CenterScreen;

        // The top bar and the status line always stay visible; the list and log sit
        // in a scrolling panel that scrolls instead of squeezing on small screens.
        StillPanel root = new StillPanel();
        root.Dock = DockStyle.Fill; root.AutoScroll = true; root.AutoScrollMinSize = new Size(280, 150);

        // Top bar wraps onto more lines when the window is narrow.
        FlowLayoutPanel top = new FlowLayoutPanel();
        top.Dock = DockStyle.Top; top.AutoSize = true; top.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        top.Padding = new Padding(2); top.WrapContents = true;
        selectAll.Text = "전체 선택"; selectAll.AutoSize = true; selectAll.Margin = new Padding(4, 6, 6, 2);
        selectAll.CheckedChanged += delegate { if (!syncing) SetAllWithNotice(selectAll.Checked); };
        removeButton.Text = "제거"; removeButton.AutoSize = true; removeButton.Font = new Font(Font, FontStyle.Bold);
        removeButton.Margin = new Padding(2);
        removeButton.Click += delegate { DoRemove(); };
        tips.SetToolTip(removeButton, "체크한 항목을 한꺼번에 지웁니다");
        rescanButton.Text = "다시 검색"; rescanButton.AutoSize = true; rescanButton.Margin = new Padding(2);
        rescanButton.Click += delegate { StartScan(); };
        hostInfo.Text = "PC 이름·IP 기록"; hostInfo.AutoSize = true; hostInfo.Checked = true;
        hostInfo.Margin = new Padding(8, 6, 4, 2);
        tips.SetToolTip(hostInfo, "삭제 확인 및 제출용입니다");
        logsButton.Text = "기록 열기"; logsButton.AutoSize = true; logsButton.Margin = new Padding(2);
        tips.SetToolTip(logsButton, "실행 파일 옆의 egg_cleaner.log 를 엽니다");
        logsButton.Click += delegate {
            try { if (File.Exists(backend.LogFile)) Process.Start("notepad.exe", "\"" + backend.LogFile + "\""); else MessageBox.Show(this, "아직 기록이 없습니다.", Text); }
            catch { }
        };
        stopButton.Text = "중단"; stopButton.AutoSize = true; stopButton.Margin = new Padding(2); stopButton.Enabled = false;
        tips.SetToolTip(stopButton, "지금 하던 항목까지만 마치고 멈춥니다");
        stopButton.Click += delegate {
            if (!removing || stopAsked) return;
            stopAsked = true; stopButton.Enabled = false;
            backend.RequestCancel();
            status.Text = "중단 요청: 지금 하던 항목을 마치는 중입니다...";
        };
        altOn.Text = "제거 후 추천 프로그램 설치"; altOn.AutoSize = true; altOn.Margin = new Padding(8, 6, 4, 2);
        tips.SetToolTip(altOn, "기관에서도 무료인 프로그램을 공식 사이트에서 받아 설치합니다 ([추천 프로그램] 탭에서 고름)");
        audienceLabel.Text = "쓰는 곳"; audienceLabel.AutoSize = true; audienceLabel.Margin = new Padding(8, 8, 0, 2);
        audienceBox.DropDownStyle = ComboBoxStyle.DropDownList; audienceBox.Items.AddRange(Backend.AudienceNames);
        audienceBox.SelectedIndex = Backend.Audience; audienceBox.Margin = new Padding(2, 4, 4, 2);
        audienceBox.Width = TextRenderer.MeasureText("공공기관", Font).Width + SystemInformation.VerticalScrollBarWidth + 12;
        tips.SetToolTip(audienceBox, "같은 프로그램도 회사, 공공기관, 학교마다 사용 조건이 다릅니다. 고른 곳에 맞춰 안내합니다");
        audienceBox.SelectedIndexChanged += delegate { Backend.Audience = audienceBox.SelectedIndex; ApplyAudience(); };
        altOn.CheckedChanged += delegate {
            if (altOn.Checked) { tabs.SelectedIndex = 1; return; }
            filling = true;
            foreach (ListViewItem it in altList.Items) it.Checked = false;
            filling = false;
        };
        fontButton.Text = "글꼴 안내"; fontButton.AutoSize = true; fontButton.Margin = new Padding(2);
        tips.SetToolTip(fontButton, "유료 글꼴 점검과 누구나 무료인 학교 안심글꼴 안내");
        fontButton.Click += delegate {
            string m = "글꼴은 이 프로그램이 지우지 않습니다. 한컴오피스나 MS 오피스와 함께 설치된 글꼴까지 지울 위험이 있기 때문입니다.\n\n"
                     + "교육부와 한국교육학술정보원의 교육저작권지원센터에서 다음을 받을 수 있습니다.\n"
                     + "- 교육기관 글꼴(폰트) 점검 프로그램: 설치된 글꼴 중 유료·개인용 글꼴을 찾아 줍니다.\n"
                     + "- 학교 안심글꼴: 개인, 학교, 기관, 기업 누구나 목적 제한 없이 무료로 쓸 수 있습니다(OFL).\n\n"
                     + "교육저작권지원센터(copyright.keris.or.kr)를 열까요?";
            if (MessageBox.Show(this, m, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                try { Process.Start("https://copyright.keris.or.kr/"); } catch { }
        };
        versionButton.Text = "새 판 확인";
        tips.SetToolTip(versionButton, "GitHub 릴리스에서 알닦이의 최신 판을 확인합니다");
        versionButton.Click += delegate { CheckVersion(); };
        top.Controls.AddRange(new Control[] { selectAll, removeButton, stopButton, rescanButton, audienceLabel, audienceBox, altOn, hostInfo, logsButton, fontButton, versionButton });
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
        list.Columns.Add("이름", 190); list.Columns.Add("버전", 56); list.Columns.Add("설치일", 82);
        list.Columns.Add("상태", 58); list.Columns.Add("기관 사용", 86); list.Columns.Add("구분", 80);
        list.Columns.Add("방식", 56); list.Columns.Add("게시자", 120); list.Columns.Add("안내", 200);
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
        altList.Columns.Add("프로그램", 120); altList.Columns.Add("용도", 110); altList.Columns.Add("기관 사용", 70);
        altList.Columns.Add("크기", 60); altList.Columns.Add("출처", 120); altList.Columns.Add("상태", 60); altList.Columns.Add("안내", 200);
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
                if (it != e.Item && o != null && o.AltFor == r.AltFor && o.Purpose == r.Purpose) it.Checked = false;
            }
            filling = false;
        };
        TabPage removePage = new TabPage("점검할 프로그램"); removePage.Controls.Add(list);
        TabPage altPage = new TabPage("추천 프로그램");
        FlowLayoutPanel altBar = new FlowLayoutPanel();
        altBar.Dock = DockStyle.Top; altBar.AutoSize = true; altBar.AutoSizeMode = AutoSizeMode.GrowAndShrink; altBar.WrapContents = true;
        altInstallButton.Text = "고른 프로그램만 설치"; altInstallButton.AutoSize = true; altInstallButton.AutoSizeMode = AutoSizeMode.GrowAndShrink;
        altInstallButton.MinimumSize = Size.Empty; altInstallButton.Padding = new Padding(4, 0, 4, 0); altInstallButton.Margin = new Padding(2);
        tips.SetToolTip(altInstallButton, "아무것도 지우지 않고, 아래에서 고른 프로그램만 설치합니다");
        altInstallButton.Click += delegate { DoInstallAlts(); };
        Label altHint = new Label(); altHint.AutoSize = true; altHint.Margin = new Padding(6, 7, 2, 2);
        altHint.Text = "또는 위의 [제거 후 추천 프로그램 설치]에 체크하고 [제거]를 누르면 지운 뒤 설치합니다.";
        altBar.Controls.Add(altInstallButton); altBar.Controls.Add(altHint);
        altPage.Controls.Add(altList); altPage.Controls.Add(altBar);
        tabs.Dock = DockStyle.Fill; tabs.TabPages.Add(removePage); tabs.TabPages.Add(altPage);

        progress.Dock = DockStyle.Bottom; progress.Height = 10; progress.Visible = false;
        progress.Style = ProgressBarStyle.Marquee; progress.MarqueeAnimationSpeed = 30;

        logBox.Dock = DockStyle.Fill; logBox.Multiline = true; logBox.ReadOnly = true;
        logBox.ScrollBars = ScrollBars.Both; logBox.WordWrap = false; logBox.Font = new Font("Consolas", 8.5f);
        logBox.BorderStyle = BorderStyle.None;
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
        Controls.Add(root); Controls.Add(progress); Controls.Add(status); Controls.Add(top);
        Load += delegate {
            try { split.SplitterDistance = Math.Max(split.Panel1MinSize, split.Height - 80); } catch { }
        };
        Shown += delegate { StartScan(); };
        // Closing while the hidden script runs would leave uninstallers going on unseen.
        FormClosing += delegate(object s, FormClosingEventArgs e) {
            if (!busy || testMode) return;
            e.Cancel = true;
            MessageBox.Show(this, removing ? "제거하는 중에는 닫을 수 없습니다. [중단]을 누르면 지금 하던 항목까지만 마치고 멈춥니다. 멈춘 뒤에 닫으세요."
                                           : "검색이 끝난 뒤에 닫을 수 있습니다.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
        };
    }

    void Log(string line)
    {
        if (IsDisposed || Disposing) return;
        if (InvokeRequired) { try { BeginInvoke(new Action<string>(Log), line); } catch (InvalidOperationException) { } return; }
        int done, total; string text;
        if (Backend.IsProgress(line, out done, out total, out text))
        {
            if (total > 0)
            {
                progress.Style = ProgressBarStyle.Continuous;
                progress.Maximum = total; progress.Value = Math.Min(done, total);
            }
            if (!stopAsked) status.Text = string.Format("제거하는 중 ({0}/{1}): {2}", done, total, text);
            return;
        }
        logBox.AppendText(line + Environment.NewLine);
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
        removeButton.Enabled = rescanButton.Enabled = selectAll.Enabled = hostInfo.Enabled = altOn.Enabled = altInstallButton.Enabled = !on;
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
        foreach (ListViewItem it in list.Items) { Row r = it.Tag as Row; if (r != null && r.Checkable) it.Checked = on; }
        settingAll = false;
    }

    void SetAllWithNotice(bool on)
    {
        SetAll(on);
        string msg = AllNotice(on);
        if (msg != "") MessageBox.Show(this, msg, Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    public static string RowNotice(Row r)
    {
        if (r.Antivirus)
            return "'" + r.Name + "'은(는) 백신 프로그램입니다.\n기관에서 쓰려면 기업용 라이선스가 필요합니다.\n지우면 Windows 보안(Defender)이 대신 켜집니다.";
        return "'" + r.Name + "'은(는) 학교, 공공기관, 회사에서도 무료로 쓸 수 있는 제품입니다.\n(알툴즈 라이선스 정책: 알캡처, 알송은 어디서나 무료)\n꼭 지워야 하는지 확인하세요.";
    }

    // Text for select-all (on) or clear-all (off); empty when no row has a note.
    public string AllNotice(bool on)
    {
        StringBuilder sb = new StringBuilder();
        foreach (ListViewItem it in list.Items)
        {
            Row r = it.Tag as Row;
            if (r != null && r.Checkable && r.Notice != "") sb.AppendFormat("- {0}: {1}\n", r.Name, r.Notice);
        }
        if (sb.Length == 0) return "";
        return (on ? "전체 선택했습니다. 아래 항목도 함께 선택되었으니 확인하세요.\n\n"
                   : "전체 해제했습니다. 참고로 아래 항목이 목록에 있습니다.\n\n") + sb.ToString();
    }

    void SyncSelectAll()
    {
        int can = 0, on = 0;
        foreach (ListViewItem it in list.Items) { Row r = it.Tag as Row; if (r == null || !r.Checkable) continue; can++; if (it.Checked) on++; }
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
            ListViewItem it = new ListViewItem(new string[] { r.Name, r.Version, r.InstallDate, r.State, r.Use, r.Class, r.Method, r.Publisher, r.Advice });
            it.ToolTipText = Backend.Explain(r);
            it.Tag = r;
            if (!r.Checkable) it.ForeColor = SystemColors.GrayText;
            list.Items.Add(it);
            it.Checked = r.DefaultChecked;
        }
        list.EndUpdate();
        // Fit each column to its content and header; long names wrap into the tooltip.
        for (int c = 0; c < list.Columns.Count; c++)
        {
            list.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.HeaderSize);
            int header = list.Columns[c].Width;
            if (rows.Count > 0) list.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.ColumnContent);
            int w = Math.Max(header, list.Columns[c].Width);
            list.Columns[c].Width = c == 0 ? Math.Min(w + 8, 260) : w + 4;
        }
        // The last column takes the rest of the width (no needless horizontal scroll bar).
        if (list.Columns.Count > 0) list.Columns[list.Columns.Count - 1].Width = -2;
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
    }

    void FillAlts(List<Row> alts)
    {
        bool keep = altOn.Checked;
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
                g = new ListViewGroup(r.AltFor, r.AltFor == "" ? "그 밖의 추천 (기관에서도 무료)" : Backend.ForLabel(r.AltFor) + " 대신");
                altList.Groups.Add(g); groups[r.AltFor] = g;
            }
            ListViewItem it = new ListViewItem(new string[] { r.Name, r.Purpose, r.Use, r.SizeMB > 0 ? r.SizeMB + " MB" : "-",
                                                              r.Host == "" ? "Windows" : r.Host, r.State, r.Note }, g);
            it.ToolTipText = Backend.Explain(r);
            it.Tag = r;
            if (!r.Checkable) it.ForeColor = SystemColors.GrayText;
            altList.Items.Add(it);
            it.Checked = keep && r.Checkable && picked.Contains(r.Token);
        }
        altList.EndUpdate();
        for (int c = 0; c < altList.Columns.Count; c++)
        {
            altList.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.HeaderSize);
            int header = altList.Columns[c].Width;
            if (alts.Count > 0) altList.AutoResizeColumn(c, ColumnHeaderAutoResizeStyle.ColumnContent);
            altList.Columns[c].Width = Math.Max(header, altList.Columns[c].Width) + 4;
        }
        if (altList.Columns.Count > 0) altList.Columns[altList.Columns.Count - 1].Width = -2;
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
    public void PickAltForTest(string token) { altOn.Checked = true; foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (r != null && r.Token == token) it.Checked = true; } }

    // Called on the UI thread when a scan finishes (the window is still busy then).
    public void AfterScan(List<Row> all)
    {
        Fill(all);
        List<Row> rows = new List<Row>();
        foreach (Row r in all) if (!r.IsAlt) rows.Add(r);
        int target = 0;
        foreach (Row r in rows) if (r.DefaultChecked) target++;
        SetBusy(false, string.Format("{0}개 찾음, {1}개 선택됨. 고른 뒤 [제거]를 누르세요.", rows.Count, target));
    }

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

    void StartScan()
    {
        SetBusy(true, "점검할 프로그램을 찾는 중...");
        Thread t = new Thread(delegate() {
            try
            {
                List<Row> rows = backend.Scan(Log);
                BeginInvoke(new Action(delegate { AfterScan(rows); }));
            }
            catch (Exception e)
            {
                BeginInvoke(new Action(delegate { SetBusy(false, "검색 실패: " + e.Message); }));
            }
        });
        t.IsBackground = true;
        t.Start();
    }

    void DoRemove()
    {
        List<Row> sel = Checked();
        sel.AddRange(AltChecked());
        if (sel.Count == 0) { MessageBox.Show(this, "제거하거나 설치할 항목을 고르세요.", Text); return; }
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

        bool host = hostInfo.Checked;
        removing = true; stopAsked = false;
        SetBusy(true, "제거하는 중... 제거 창이 뜨면 안내를 따르세요.");
        logBox.Clear();
        Thread t = new Thread(delegate() {
            string done;
            try
            {
                int rc = backend.Remove(tokens, host, Log);
                done = rc == 0 ? "완료: 선택한 항목을 모두 처리했습니다."
                     : rc == 3010 ? "완료: 재부팅하면 사용 중이던 파일까지 정리됩니다."
                     : stopAsked ? "중단했습니다. 지운 것과 남은 것은 아래 기록에 있습니다."
                     : "일부가 남았거나 실패했습니다. 아래 기록을 확인하고 다시 시도하세요.";
                if (openOnly && rc != 1) done += " 알약 등은 열린 제거 창에서 직접 마치세요.";
            }
            catch (Exception e)
            {
                done = "제거 실패: " + e.Message;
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
        if (removeCount > 0) msg.AppendFormat("선택한 {0}개를 제거합니다.\n\n", removeCount);
        if (auto > 0) msg.AppendFormat("- 이스트소프트 제품 {0}개: 자동으로 조용히 지우고 남은 파일까지 정리합니다.\n", auto);
        if (quiet > 0) msg.AppendFormat("- 다른 회사 프로그램 {0}개: 그 프로그램의 제거 도구로 조용히 지웁니다(남은 설정은 그대로 둡니다). 안 되면 제거 창을 엽니다.\n", quiet);
        if (ui > 0) msg.AppendFormat("- 그 밖의 프로그램 {0}개: 프로그램마다 제거 창이 하나씩 뜹니다. 창의 안내를 따라 마치면 다음 창이 뜹니다.\n", ui);
        if (open > 0) msg.AppendFormat("- 알약 등 {0}개: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 창의 안내에 따라 직접 마치세요.\n", open);
        if (antivirus) msg.Append("\n알약(백신)을 지우면 Windows 보안(Defender)이 대신 켜집니다.\n");
        if (alts.Count > 0)
        {
            msg.AppendFormat("\n추천 프로그램 {0}개를 공식 사이트에서 받아 설치합니다(지우기 전에 먼저 받아 확인합니다).\n", alts.Count);
            foreach (Row a in alts)
                msg.AppendFormat("- {0} ({1}): {2}{3}\n", a.Name, a.Purpose, a.Host == "" ? "Windows에 들어 있음" : a.Host + (a.SizeMB > 0 ? ", 약 " + a.SizeMB + " MB" : ""),
                                 a.State.StartsWith("설치됨") && a.Checkable ? " (이미 설치됨: 최신 판이면 건너뛰고, 아니면 업데이트)" : "");
        }
        msg.Append("\n진행 중에는 [중단]으로 멈출 수 있습니다(지금 하던 항목까지는 마칩니다).\n계속할까요?");
        return msg.ToString();
    }

    // Install the picked alternatives without removing anything.
    void DoInstallAlts()
    {
        List<Row> alts = new List<Row>();
        foreach (ListViewItem it in altList.Items) { Row r = it.Tag as Row; if (it.Checked && r != null) alts.Add(r); }
        if (alts.Count == 0) { MessageBox.Show(this, "설치할 프로그램을 아래 목록에서 고르세요.", Text); return; }
        if (MessageBox.Show(this, ConfirmText(alts), Text, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
        List<string> tokens = new List<string>();
        foreach (Row r in alts) tokens.Add(r.Token);
        bool host = hostInfo.Checked;
        removing = true; stopAsked = false;
        SetBusy(true, "추천 프로그램을 설치하는 중...");
        logBox.Clear();
        Thread t = new Thread(delegate() {
            string done;
            try
            {
                int rc = backend.Remove(tokens, host, Log, false);
                done = rc == 0 || rc == 3010 ? "완료: 고른 프로그램을 설치했습니다."
                     : stopAsked ? "중단했습니다. 아래 기록을 확인하세요."
                     : "설치하지 못한 것이 있습니다. 아래 기록을 확인하세요.";
            }
            catch (Exception e) { done = "설치 실패: " + e.Message; }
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
                    if (err != null) { ShowLink("최신 판을 확인하지 못했습니다 (" + err + ").\n지금 판: " + mine + "\n릴리스 페이지에서 직접 확인하세요.", Backend.ReleasesUrl); return; }
                    int c = Backend.CompareToCurrent(tag, current);
                    if (c <= 0 && c != -2) MessageBox.Show(this, "최신 판입니다 (지금 판 " + mine + ", 최신 릴리스 " + tag + ").", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    else ShowLink("새 판이 있습니다: " + tag + " (지금 판 " + mine + ").\n아래 링크에서 받으세요.", "https://github.com/" + Backend.Repo + "/releases/tag/" + tag);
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
            Button open = new Button(); open.Text = "웹 브라우저로 열기"; open.AutoSize = true;
            Button copy = new Button(); copy.Text = "링크 복사"; copy.AutoSize = true;
            Button close = new Button(); close.Text = "닫기"; close.AutoSize = true; close.DialogResult = DialogResult.Cancel;
            open.Click += delegate { try { Process.Start(url); } catch { } d.Close(); };
            copy.Click += delegate { try { Clipboard.SetText(url); copy.Text = "복사했습니다"; } catch { } };
            b.Controls.AddRange(new Control[] { open, copy, close });
            f.Controls.AddRange(new Control[] { m, box, b });
            d.Controls.Add(f); d.CancelButton = close; d.AcceptButton = open;
            d.ShowDialog(this);
        }
    }

    void StartScanAfter(string done)
    {
        StartScan();
        Log(done);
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
                else if (b != null) File.AppendAllText(b.LogFile, DateTime.Now.ToString("HH:mm:ss") + " " + text + Environment.NewLine, new UTF8Encoding(false));
            }
            catch { }
            if (excFile == null) MessageBox.Show("오류가 났습니다. 자세한 내용은 기록 파일에 남겼습니다.\n\n" + e.Exception.Message, "egg_cleaner");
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
            Application.Run(new MainForm(b));
            return 0;
        }
        catch (Exception e)
        {
            if (args.Length == 0) MessageBox.Show("egg_cleaner: " + e.Message, "egg_cleaner");
            return 2;
        }
        finally
        {
            if (b != null) b.Cleanup();
        }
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
            f.AfterScan(jsonFile != null ? Backend.ParseRows(File.ReadAllText(jsonFile, Encoding.UTF8)) : b.Scan(null));
            Dump(o, "scan", f);
            o.Add("notice-all-on|" + f.AllNotice(true).Replace("\n", " / "));
            o.Add("notice-all-off|" + f.AllNotice(false).Replace("\n", " / "));
            o.Add("logfile|" + b.LogFile);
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
            string longText = "완료: 재부팅하면 사용 중이던 파일까지 정리됩니다. 알약 등은 열린 제거 창에서 직접 마치세요.";
            o.Add("status-wide|" + f.StatusCheck(900, "완료: 선택한 항목을 모두 지웠습니다."));
            o.Add("status-narrow|" + f.StatusCheck(320, longText));
            if (remove)
            {
                List<string> tokens = new List<string>();
                foreach (Row r in f.Checked()) if (!tokens.Contains(r.Token)) tokens.Add(r.Token);
                int rc = b.Remove(tokens, true, delegate(string line) { o.Add("log|" + line); });
                o.Add("remove-exit|" + rc);
                f.BeginBusyForTest();
                f.AfterScan(b.Scan(null));
                Dump(o, "after", f);
            }
        }
    }
}
