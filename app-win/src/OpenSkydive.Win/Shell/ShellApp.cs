using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Coordinates tray, single-instance activation, protocol URLs, service supervision, and shell windows.
/// </summary>
public sealed class ShellApp
{
    private Window? _mainWindow;

    public ICommandBarHost CommandBar { get; set; } = new NoOpCommandBarHost();

    public void Launch(string[] args)
    {
        _mainWindow = new Window
        {
            Title = "OpenSkydive",
            Content = new Grid
            {
                Children =
                {
                    new TextBlock
                    {
                        Text = "OpenSkydive",
                        HorizontalAlignment = HorizontalAlignment.Center,
                        VerticalAlignment = VerticalAlignment.Center
                    }
                }
            }
        };
        _mainWindow.Activate();
    }
}
