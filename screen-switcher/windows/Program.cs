using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Переключатель экранов")]
[assembly: AssemblyProduct("Переключатель экранов")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace ScreenSwitcher
{
    static class Program
    {
        [STAThread]
        static void Main()
        {
            bool first;
            using (var mutex = new Mutex(true, "ScreenSwitcher.OneInstance", out first))
            {
                if (!first)
                {
                    MessageBox.Show("Программа уже запущена. Её значок рядом с часами.", "Переключатель экранов");
                    return;
                }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new MainForm());
            }
        }
    }

    class MainForm : Form
    {
        [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint key);
        [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);

        static readonly ScreenLayout[] Order = { ScreenLayout.Internal, ScreenLayout.External, ScreenLayout.Extend, ScreenLayout.Clone };
        static readonly string[] Titles = { "Только ноутбук", "Только телек", "Оба экрана", "Одинаково" };

        readonly TableLayoutPanel screens;
        readonly Label status;
        readonly NotifyIcon tray;
        readonly System.Windows.Forms.Timer refresh;
        bool busy, quitting, hintShown;

        public MainForm()
        {
            Text = "Переключатель экранов";
            Font = new Font("Segoe UI", 10f);
            AutoScaleMode = AutoScaleMode.Font;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.White;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Icon = MakeIcon();

            var root = new TableLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, ColumnCount = 1, Padding = new Padding(16) };
            var buttons = new TableLayoutPanel { AutoSize = true, ColumnCount = 2, Margin = new Padding(0) };
            for (int i = 0; i < Order.Length; i++)
            {
                var l = Order[i];
                var b = new Button { Text = Titles[i] + "\nCtrl+Alt+" + (i + 1), Size = new Size(230, 64), Margin = new Padding(4), FlatStyle = FlatStyle.System };
                b.Click += delegate { Switch(l); };
                buttons.Controls.Add(b);
            }
            screens = new TableLayoutPanel { AutoSize = true, ColumnCount = 1, Margin = new Padding(0, 12, 0, 0) };
            status = new Label { AutoSize = true, MaximumSize = new Size(470, 0), ForeColor = Color.DimGray, Margin = new Padding(4, 12, 4, 0) };
            root.Controls.Add(buttons); root.Controls.Add(screens); root.Controls.Add(status);
            Controls.Add(root);

            var menu = new ContextMenuStrip();
            menu.Items.Add("Открыть", null, delegate { ShowWindow(); });
            menu.Items.Add(new ToolStripSeparator());
            for (int i = 0; i < Order.Length; i++) { var l = Order[i]; menu.Items.Add(Titles[i], null, delegate { Switch(l); }); }
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Выход", null, delegate { quitting = true; Close(); });
            tray = new NotifyIcon { Icon = Icon, Text = Text, ContextMenuStrip = menu, Visible = true };
            tray.MouseDoubleClick += delegate { ShowWindow(); };

            // Windows присылает несколько сообщений подряд, ждём, пока всё успокоится.
            refresh = new System.Windows.Forms.Timer { Interval = 700 };
            refresh.Tick += delegate { refresh.Stop(); if (!busy) Reload(); };
            Reload();
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            var taken = new List<string>();
            for (int i = 0; i < Order.Length; i++)
                if (!RegisterHotKey(Handle, i + 1, 0x4003, (uint)(Keys.D1 + i))) taken.Add("Ctrl+Alt+" + (i + 1));
            if (taken.Count > 0) status.Text = "Заняты другой программой: " + string.Join(", ", taken) + ".";
        }

        protected override void OnHandleDestroyed(EventArgs e)
        {
            for (int i = 0; i < Order.Length; i++) UnregisterHotKey(Handle, i + 1);
            base.OnHandleDestroyed(e);
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == 0x0312) { int i = (int)m.WParam - 1; if (i >= 0 && i < Order.Length) Switch(Order[i]); }
            base.WndProc(ref m);
            if (m.Msg == 0x007E && refresh != null) { refresh.Stop(); refresh.Start(); } // WM_DISPLAYCHANGE
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (!quitting && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true;
                Hide();
                if (!hintShown) tray.ShowBalloonTip(3000, Text, "Программа работает рядом с часами. Закрыть совсем: правая кнопка по значку, «Выход».", ToolTipIcon.Info);
                hintShown = true;
            }
            else tray.Visible = false;
            base.OnFormClosing(e);
        }

        void ShowWindow()
        {
            Reload();
            Show();
            WindowState = FormWindowState.Normal;
            Activate();
        }

        void Reload()
        {
            List<Screen1> list;
            try { list = Display.Active(); }
            catch (Exception ex) { status.Text = ex.Message; return; }

            screens.SuspendLayout();
            foreach (var c in screens.Controls.Cast<Control>().ToList()) c.Dispose();
            screens.Controls.Clear();
            foreach (var s in list) screens.Controls.Add(Row(s));
            screens.ResumeLayout(true);
        }

        Control Row(Screen1 s)
        {
            var p = new TableLayoutPanel { AutoSize = true, ColumnCount = 3, Margin = new Padding(0, 0, 0, 8) };
            var title = new Label { Text = s.Name, AutoSize = true, Font = new Font(Font, FontStyle.Bold), Margin = new Padding(4, 4, 4, 2) };
            p.Controls.Add(title, 0, 0);
            p.SetColumnSpan(title, 3);

            var box = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 220, Margin = new Padding(4, 5, 4, 4) };
            foreach (var m in s.Modes) box.Items.Add(m);
            box.SelectedItem = s.Current;
            var set = new Button { Text = "Поставить", Size = new Size(110, 32), FlatStyle = FlatStyle.System };
            set.Click += delegate { if (box.SelectedItem != null) SetMode(s, (Mode)box.SelectedItem); };
            p.Controls.Add(box, 0, 1);
            p.Controls.Add(set, 1, 1);
            if (s.Native.HasValue)
            {
                var n = s.Native.Value;
                var best = new Button { Text = "Родное", Size = new Size(110, 32), FlatStyle = FlatStyle.System, Enabled = !n.Equals(s.Current) };
                best.Click += delegate { SetMode(s, n); };
                p.Controls.Add(best, 2, 1);
            }
            return p;
        }

        void Switch(ScreenLayout l)
        {
            Change(delegate
            {
                int inside, outside;
                Display.Connected(out inside, out outside);
                if (l != ScreenLayout.Internal && outside == 0)
                    throw new Exception("Телек не найден. Проверь кабель HDMI и включи телек.");
                if (l != ScreenLayout.External && inside == 0)
                    throw new Exception("Экран ноутбука не найден. Возможно, закрыта крышка.");
                Display.Apply(l);
            });
        }

        void SetMode(Screen1 s, Mode m)
        {
            if (m.Equals(s.Current)) { status.Text = "Этот режим уже стоит."; return; }
            Change(delegate { Display.SetMode(s.Device, m); });
        }

        // Меняет экран и сам возвращает всё назад, если за 15 секунд никто не подтвердил.
        void Change(Action action)
        {
            if (busy) return;
            busy = true;
            try
            {
                var before = Display.Save();
                action();
                bool keep;
                using (var c = new ConfirmForm()) keep = c.ShowDialog() == DialogResult.OK;
                if (!keep) Display.Restore(before);
                status.Text = keep ? "Готово." : "Вернул как было.";
            }
            catch (Exception ex)
            {
                status.Text = ex.Message;
                if (!Visible) tray.ShowBalloonTip(4000, Text, ex.Message, ToolTipIcon.Warning);
            }
            finally { busy = false; }
            Reload();
        }

        static Icon MakeIcon()
        {
            using (var b = new Bitmap(32, 32))
            {
                using (var g = Graphics.FromImage(b))
                {
                    g.Clear(Color.Transparent);
                    g.FillRectangle(Brushes.RoyalBlue, 1, 3, 30, 20);
                    g.FillRectangle(Brushes.White, 4, 6, 24, 14);
                    g.FillRectangle(Brushes.RoyalBlue, 14, 23, 4, 4);
                    g.FillRectangle(Brushes.RoyalBlue, 8, 27, 16, 3);
                }
                return Icon.FromHandle(b.GetHicon());
            }
        }
    }

    class ConfirmForm : Form
    {
        int left = 15;
        readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 1000 };

        public ConfirmForm()
        {
            Text = "Всё видно?";
            Font = new Font("Segoe UI", 11f);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = false;
            TopMost = true;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.White;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;

            var root = new TableLayoutPanel { AutoSize = true, ColumnCount = 2, Padding = new Padding(16) };
            var text = new Label { AutoSize = true, Margin = new Padding(4, 4, 4, 16) };
            Action show = delegate { text.Text = "Оставить так?\nЕсли ничего не нажать, верну как было через " + left + " с."; };
            show();
            var ok = new Button { Text = "Оставить", Size = new Size(150, 40), DialogResult = DialogResult.OK, FlatStyle = FlatStyle.System };
            var no = new Button { Text = "Вернуть", Size = new Size(150, 40), DialogResult = DialogResult.Cancel, FlatStyle = FlatStyle.System };
            root.Controls.Add(text, 0, 0); root.SetColumnSpan(text, 2);
            root.Controls.Add(ok, 0, 1); root.Controls.Add(no, 1, 1);
            Controls.Add(root);
            AcceptButton = ok; CancelButton = no;

            timer.Tick += delegate { if (--left <= 0) DialogResult = DialogResult.Cancel; else show(); };
            Shown += delegate { timer.Start(); Activate(); };
            FormClosed += delegate { timer.Stop(); };
        }

        // Windows ещё двигает экраны, поэтому держим окно по центру главного.
        protected override void WndProc(ref Message m)
        {
            base.WndProc(ref m);
            if (m.Msg == 0x007E && IsHandleCreated) CenterToScreen();
        }
    }
}
