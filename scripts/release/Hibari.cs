// Hibari.exe: entry point of the portable release.
// Starts the Flutter app (ui\hibari.exe), which starts the backend with the bundled Python. The app
// lives in ui\ because its build has a data\ folder of its own next to the exe; Hibari.exe stays at the
// top so shortcuts, and the updater of older versions, keep starting the right thing.
// Built by scripts/build_release.py with the .NET Framework csc.exe that ships with Windows.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows.Forms;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        string app = Path.Combine(dir, "ui", "hibari.exe");
        if (!File.Exists(app) || !File.Exists(Path.Combine(dir, "runtime", "python", "pythonw.exe")))
        {
            MessageBox.Show("找不到 ui\\hibari.exe 或 runtime\\python。\n请把压缩包完整解压后再运行 Hibari.exe。",
                "雲雀 Hibari", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return;
        }
        var psi = new ProcessStartInfo(app, string.Join(" ", args.Select(a => "\"" + a + "\"")))
        {
            WorkingDirectory = dir,
            UseShellExecute = false,
        };
        Process.Start(psi);
    }
}
