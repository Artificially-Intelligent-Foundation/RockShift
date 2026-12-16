using Microsoft.UI.Xaml;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win;

public partial class App : Application
{
    private ShellApp? _shell;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        _shell = new ShellApp();
        _shell.Launch(Environment.GetCommandLineArgs());
    }
}
