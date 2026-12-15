using System;
using System.Diagnostics;

// Build as a Windows application so neither launcher nor Node needs a console.
internal static class DashboardLauncher
{
    private static int Main(string[] args)
    {
        try
        {
            var start = new ProcessStartInfo {
                FileName = args[0],
                UseShellExecute = false,
                CreateNoWindow = true
            };
            switch (args[1])
            {
                case "Host":
                    start.EnvironmentVariables["DESK_BIND"] = args[2];
                    start.Arguments = "--env-file=.env dashboard.mjs";
                    break;
                case "Collector":
                    start.EnvironmentVariables["DESK_NAME"] = args[3];
                    start.Arguments = "--env-file=.env dashboard.mjs collect http://" + args[2] + ":4320";
                    break;
                case "QuotaDesk":
                    start.Arguments = "bin/quota-desk.mjs";
                    break;
                default:
                    return 2;
            }
            using (var child = Process.Start(start))
            {
                child.WaitForExit();
                return child.ExitCode;
            }
        }
        catch (Exception)
        {
            return 1;
        }
    }
}
