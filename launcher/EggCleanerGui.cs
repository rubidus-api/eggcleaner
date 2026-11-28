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
using System.Reflection;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

[assembly: AssemblyTitle("ALTools Cleaner (egg_cleaner)")]
[assembly: AssemblyDescription("Tidy up ESTsoft ALTools and its leftovers for a clean reinstall or removal")]
[assembly: AssemblyProduct("egg_cleaner")]
[assembly: AssemblyVersion("0.1.0.0")]
[assembly: AssemblyFileVersion("0.1.0.0")]

class Row
{
    public string Token;      // P:<product> or K:<registry key path>
    public string Name, Version, Publisher, Class, Method;
    public string Notice = "";   // short note shown in the list; non-empty rows get a notice when checked
    public bool Antivirus;
    public bool OpenOnly;        // ALYac and other ESTsecurity products: the tool only opens their uninstaller
    public string InstallDate = "", DateFrom = "", State = "", Use = "-";
    public bool Checkable, DefaultChecked;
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
            r.InstallDate = S(d, "InstallDate"); r.DateFrom = S(d, "InstallDateFrom");
            r.State = StateText(S(d, "State")); r.Use = UseText(S(d, "InstitutionUse"));
            if (cls == "Target")
            {
                r.Token = "P:" + prod; r.Class = "알툴즈"; r.Method = "자동";
                r.Checkable = true; r.DefaultChecked = true;
            }
            else
            {
                r.Token = "K:" + S(d, "KeyPath");
                if (cls == "Protected") r.Class = "알약 등";
                else if (cls == "Unlisted") r.Class = "이스트소프트";
                else r.Class = "의심";
                r.Method = !can ? "없음" : r.OpenOnly ? "제거 창 열기" : "제거 창";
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
            r.Version = ""; r.Publisher = ""; r.Class = "알툴즈 남은 파일"; r.Method = "자동";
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
            r.Version = ""; r.Publisher = ""; r.Class = "알툴즈 남은 파일"; r.Method = "자동";
            r.Checkable = true; r.DefaultChecked = true; r.State = "남은 파일"; r.Use = "설치 도구";
            rows.Add(r);
        }
        rows.Sort(delegate(Row x, Row y) {
            int c = Rank(x).CompareTo(Rank(y));
            return c != 0 ? c : string.Compare(x.Name, y.Name, StringComparison.CurrentCulture);
        });
        return rows;
    }

    public static string UseText(string v)
    {
        switch (v)
        {
            case "Licensed": return "라이선스 필요";
            case "Free": return "무료";
            case "Tool": return "설치 도구";
            case "Remove": return "삭제 대상";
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
        StringBuilder sb = new StringBuilder(r.Name);
        if (r.Publisher != "") sb.Append(" (" + r.Publisher + ")");
        sb.Append("\n");
        if (r.Token.StartsWith("P:")) sb.Append("자동: 조용히 지우고 남은 폴더, 서비스, 바로 가기까지 정리합니다.");
        else if (r.Checkable && r.OpenOnly) sb.Append("제거 창 열기: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 직접 마치세요.");
        else if (r.Checkable) sb.Append("제거 창: 설치된 앱에서 [제거]를 누른 것과 같습니다.");
        else sb.Append("제거 정보가 없어 지울 수 없습니다.");
        if (r.InstallDate != "") sb.Append("\n설치일: " + r.InstallDate + (r.DateFrom == "folder" ? " (설치 폴더를 만든 날로 추정)" : ""));
        if (r.State == "실행 중") sb.Append("\n지금 실행 중입니다. 제거하면 먼저 닫힙니다.");
        else if (r.State == "흔적만") sb.Append("\n프로그램 파일은 없고 설치 정보만 남아 있습니다.");
        else if (r.State == "남은 파일") sb.Append("\n프로그램은 지워졌고 폴더 등 남은 파일만 있습니다.");
        if (r.Use == "라이선스 필요") sb.Append("\n기관 사용: 회사, 공공기관, 학교에서는 라이선스가 필요합니다 (알툴즈 라이선스 정책).");
        else if (r.Use == "무료") sb.Append("\n기관 사용: 어디서나 무료입니다 (알툴즈 라이선스 정책).");
        else if (r.Use == "설치 도구") sb.Append("\n기관 사용: 알툴즈를 설치·업데이트하는 도구입니다.");
        else if (r.Use == "삭제 대상") sb.Append("\n기관 사용: 라이선스 정책에 무료로 나오지 않아 다른 알툴즈처럼 지웁니다.");
        if (r.Class == "의심") sb.Append("\n이름이 AL·알로 시작하는 다른 회사 프로그램입니다. 게시자를 확인하세요.");
        if (r.Antivirus) sb.Append("\n백신입니다. 지우면 Windows 보안(Defender)이 대신 켜집니다.");
        return sb.ToString();
    }

    static int Rank(Row r)
    {
        if (r.Token.StartsWith("P:")) return r.Class == "알툴즈" ? 0 : 1;
        if (r.Class == "알약 등") return 2;
        if (r.Class == "이스트소프트") return 3;
        return 4;
    }

    public int Remove(List<string> tokens, bool hostInfo, Action<string> onLine)
    {
        string sel = Path.Combine(Dir, "select.txt");
        List<string> lines = new List<string>(tokens);
        lines.Add("P:ALToolsShared");   // shared folders go only when nothing else needs them
        File.WriteAllLines(sel, lines.ToArray(), new UTF8Encoding(false));
        List<string> a = new List<string>();
        a.Add("-Mode"); a.Add("Remove"); a.Add("-Yes"); a.Add("-NoElevate");
        a.Add("-SelectFile"); a.Add(sel); a.Add("-LogDir"); a.Add(Path.Combine(Dir, "logs"));
        a.Add("-LogFile"); a.Add(LogFile);
        if (hostInfo) a.Add("-HostInfo");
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
    readonly TextBox logBox = new TextBox();
    readonly Label status = new Label();
    bool syncing, busy, filling, settingAll, testMode;

    public MainForm(Backend b)
    {
        backend = b;
        Text = "알툴즈 정리기 (egg_cleaner)";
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
        top.Controls.AddRange(new Control[] { selectAll, removeButton, rescanButton, hostInfo, logsButton });

        list.Dock = DockStyle.Fill; list.View = View.Details; list.CheckBoxes = true; list.FullRowSelect = true;
        list.ShowItemToolTips = true; list.BorderStyle = BorderStyle.None;
        list.Columns.Add("이름", 190); list.Columns.Add("버전", 56); list.Columns.Add("설치일", 82);
        list.Columns.Add("상태", 58); list.Columns.Add("기관 사용", 86); list.Columns.Add("구분", 80);
        list.Columns.Add("방식", 56); list.Columns.Add("게시자", 120);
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
        split.Panel1.Controls.Add(list); split.Panel2.Controls.Add(logBox);

        root.Controls.Add(split);
        Controls.Add(root); Controls.Add(status); Controls.Add(top);
        Load += delegate {
            try { split.SplitterDistance = Math.Max(split.Panel1MinSize, split.Height - 80); } catch { }
        };
        Shown += delegate { StartScan(); };
        // Closing while the hidden script runs would leave uninstallers going on unseen.
        FormClosing += delegate(object s, FormClosingEventArgs e) {
            if (!busy || testMode) return;
            e.Cancel = true;
            MessageBox.Show(this, "검색이나 제거가 끝난 뒤에 닫을 수 있습니다.", Text, MessageBoxButtons.OK, MessageBoxIcon.Information);
        };
    }

    void Log(string line)
    {
        if (IsDisposed || Disposing) return;
        if (InvokeRequired) { try { BeginInvoke(new Action<string>(Log), line); } catch (InvalidOperationException) { } return; }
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
        removeButton.Enabled = rescanButton.Enabled = selectAll.Enabled = hostInfo.Enabled = !on;
        UseWaitCursor = on;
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

    public void Fill(List<Row> rows)
    {
        filling = true;
        list.BeginUpdate();
        list.Items.Clear();
        foreach (Row r in rows)
        {
            ListViewItem it = new ListViewItem(new string[] { r.Name, r.Version, r.InstallDate, r.State, r.Use, r.Class, r.Method, r.Publisher });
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

    // Called on the UI thread when a scan finishes (the window is still busy then).
    public void AfterScan(List<Row> rows)
    {
        Fill(rows);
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
        SetBusy(true, "알툴즈 관련 프로그램을 찾는 중...");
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
        if (sel.Count == 0) { MessageBox.Show(this, "제거할 항목을 고르세요.", Text); return; }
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
        SetBusy(true, "제거하는 중... 제거 창이 뜨면 안내를 따르세요.");
        logBox.Clear();
        Thread t = new Thread(delegate() {
            string done;
            try
            {
                int rc = backend.Remove(tokens, host, Log);
                done = rc == 0 ? "완료: 선택한 항목을 모두 지웠습니다."
                     : rc == 3010 ? "완료: 재부팅하면 사용 중이던 파일까지 정리됩니다."
                     : "일부가 남았습니다. 아래 기록을 확인하고 다시 시도하세요.";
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
        int auto = 0, ui = 0, open = 0; bool antivirus = false;
        foreach (Row r in sel)
        {
            if (r.Antivirus) antivirus = true;
            if (r.OpenOnly) open++;
            else if (r.Token.StartsWith("P:")) auto++; else ui++;
        }
        StringBuilder msg = new StringBuilder();
        msg.AppendFormat("선택한 {0}개를 제거합니다.\n\n", sel.Count);
        if (auto > 0) msg.AppendFormat("- 알툴즈 {0}개: 자동으로 조용히 지우고 남은 파일까지 정리합니다.\n", auto);
        if (ui > 0) msg.AppendFormat("- 그 밖의 프로그램 {0}개: 프로그램마다 제거 창이 뜹니다. 창의 안내를 따르세요.\n", ui);
        if (open > 0) msg.AppendFormat("- 알약 등 {0}개: 다른 항목을 다 지운 뒤 제거 창만 열어 드립니다. 그다음은 창의 안내에 따라 직접 마치세요.\n", open);
        if (antivirus) msg.Append("\n알약(백신)을 지우면 Windows 보안(Defender)이 대신 켜집니다.\n");
        msg.Append("\n계속할까요?");
        return msg.ToString();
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
