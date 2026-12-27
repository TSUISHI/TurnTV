using System;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Windows.Forms;

// Runs beside the player. Never accept arbitrary source or destination paths.
internal static class Updater
{
    static void Launch(string exe)
    {
        Process.Start(new ProcessStartInfo(exe, "-- --resume-update") {
            WorkingDirectory = Path.GetDirectoryName(exe), UseShellExecute = false
        }).Dispose();
    }

    static string Digest(string path)
    {
        using (var stream = File.OpenRead(path))
        using (var sha = SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
    }

    [STAThread]
    static int Main(string[] args)
    {
        int pid;
        if (args.Length != 2 || !int.TryParse(args[0], out pid) || args[1].Length != 64)
            return 1;
        string root = AppDomain.CurrentDomain.BaseDirectory;
        string exe = Path.Combine(root, "TurnTVPlayer.exe");
        string staged = Path.Combine(root, "TurnTVPlayer_new.exe");
        string backup = Path.Combine(root, "TurnTVPlayer_old.exe");
        string ready = staged + "." + pid + ".ready";
        bool stopped = false;
        bool replaced = false;
        try {
            using (var player = Process.GetProcessById(pid)) {
                // Retain a handle so .NET Framework can read the exit code
                // even though the player was started by another process.
                var handle = player.Handle;
                if (!String.Equals(player.MainModule.FileName, exe, StringComparison.OrdinalIgnoreCase)
                    || Digest(staged) != args[1]) return 2;
                // The player removes this marker only after saving its session.
                File.WriteAllText(ready, "");
                if (!player.WaitForExit(60000) || player.ExitCode != 0 || File.Exists(ready))
                    return 3;
            }
            stopped = true;
            if (Digest(staged) != args[1]) throw new InvalidDataException("SHA-256 mismatch");
            File.Replace(staged, exe, backup);
            replaced = true;
            Launch(exe);
            return 0;
        } catch (Exception error) {
            if (stopped) {
                try {
                    if (replaced) File.Replace(backup, exe, null);
                    Launch(exe);
                } catch (Exception recovery) {
                    error = new AggregateException(error, recovery);
                }
                MessageBox.Show(error.Message, "TurnTVPlayer", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            return 4;
        } finally {
            try { File.Delete(ready); } catch (IOException) { }
        }
    }
}
