namespace OpenSkydive.Win.Shell;

// Keep unobserved task exceptions from terminating the app without writing activity or crash logs.
public static class CrashLog
{
    static bool installed;
    public static string FilePath => Path.Combine(AppPrefs.StateDir, "crash.log");
    public static void Install(Microsoft.UI.Xaml.Application app)
    {
        if (installed) return;
        installed = true;
        TaskScheduler.UnobservedTaskException += (_, e) => e.SetObserved();
    }
    public static void Note(string why) { }
    public static void Write(string what, Exception? ex) { }
}
