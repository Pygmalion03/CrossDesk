using System.Windows.Forms;
using CrossDesk.Core;
using CrossDesk.Windows.Beacon;
using CrossDesk.Windows.Network;
using CrossDesk.Windows.Tray;

namespace CrossDesk.Windows;

internal static class Program
{
    [STAThread]
    public static int Main()
    {
        using var singleInstance = new Mutex(initiallyOwned: true, @"Local\CrossDeskWindows", out bool createdNew);
        if (!createdNew)
        {
            return 0;
        }

        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        Directory.CreateDirectory(DeskProfile.DefaultPairingDirectory);
        Directory.CreateDirectory(DeskProfile.DefaultLogsDirectory);
        DiagnosticsLog.EnsureFileExists();
        DiagnosticsLog.Write("App", "CrossDesk Windows companion starting.");

        DeskProfile profile = DeskProfile.LoadOrCreate();

        using var host = new LanHost(profile);
        CursorBeacon.Start(
            onToggleMode: host.NotifyHotkeyToggleMode,
            onForwardToMac: host.NotifyCursorBeaconToMac,
            onLockChanged: host.NotifyCursorLockChanged,
            deskflowLogPathProvider: host.ResolveDeskflowLogPath);

        host.Start();

        try
        {
            using var tray = new TrayApp(host);
            Application.Run(tray);
        }
        finally
        {
            CursorBeacon.Stop();
            DiagnosticsLog.Write("App", "CrossDesk Windows companion stopped.");
        }

        return 0;
    }
}
