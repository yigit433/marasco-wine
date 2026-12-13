// Exercises .NET in a bottle. Build and run as both x86 and x64; prints PASS when everything worked.
//   csc /platform:x86 /r:System.Windows.Forms.dll /r:System.Drawing.dll net.cs
using System;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Net;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

static class Net
{
    static bool passed = true;

    static void Check(string name, bool ok, Stopwatch time)
    {
        Console.WriteLine("{0,-11} {1} {2} ms", name, ok ? "ok" : "FAILED", time.ElapsedMilliseconds);
        passed &= ok;
        time.Restart();
    }

    [STAThread]
    static int Main()
    {
        Console.WriteLine(IntPtr.Size * 8 + "-bit");
        var time = Stopwatch.StartNew();

        int caught = 0;
        for (int i = 0; i < 3000; i++)
            try
            {
                object nothing = null;
                if (i % 2 == 0) nothing.ToString();  // a real access violation
                throw new InvalidOperationException();
            }
            catch (Exception) { caught++; }
        Check("exceptions", caught == 3000, time);

        int finished = 0;
        var threads = Enumerable.Range(0, 16).Select(n => new Thread(() =>
        {
            for (int i = 0; i < 200; i++)
            {
                new byte[5000].ToString();
                Regex.Match("a" + i + n, @"\d+$");
                if (i % 50 == 0) Thread.Sleep(1);
            }
            Interlocked.Increment(ref finished);
        })).ToList();
        threads.ForEach(t => t.Start());
        threads.ForEach(t => t.Join());
        GC.Collect();
        Check("threads", finished == 16, time);

        double sum = 0;
        for (int i = 1; i < 20000000; i++) sum += 1.0 / i;
        Check("arithmetic", Math.Abs(sum - 17.388458) < 1e-5, time);

        bool online = false;
        try
        {
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072;  // TLS 1.2
            using (var response = (HttpWebResponse)WebRequest.Create("https://example.com/").GetResponse())
                online = response.StatusCode == HttpStatusCode.OK;
        }
        catch (WebException e) { Console.WriteLine(e.Message); }
        Check("https", online, time);

        bool clicked = false;
        var form = new Form { Text = "NET " + IntPtr.Size * 8, ClientSize = new Size(420, 160) };
        var button = new Button { Text = "Click", Location = new Point(20, 60), Size = new Size(120, 32) };
        button.Click += (o, e) => clicked = true;
        form.Controls.Add(button);
        int ticks = 0;
        var timer = new System.Windows.Forms.Timer { Interval = 500 };
        timer.Tick += (o, e) => { if (ticks++ == 0) button.PerformClick(); else if (ticks > 3) form.Close(); };
        timer.Start();
        Application.Run(form);
        Check("window", clicked, time);

        Console.WriteLine(passed ? "PASS" : "FAIL");
        return passed ? 0 : 1;
    }
}
