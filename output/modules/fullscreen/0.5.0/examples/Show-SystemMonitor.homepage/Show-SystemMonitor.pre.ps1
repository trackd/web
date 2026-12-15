. (Join-Path $env:REWIND_DOCS_DEPENDENCY_PRESENTATION 'Initialize.ps1')
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;

public static class RecordingWorkload
{
    private static readonly CancellationTokenSource Stop = new();
    private static Task[] workers = Array.Empty<Task>();
    private static double result;

    public static void Start()
    {
        workers = new[] { Task.Run(Pulse), Task.Run(Pulse) };
    }

    private static void Pulse()
    {
        var clock = Stopwatch.StartNew();
        while (!Stop.IsCancellationRequested && clock.Elapsed.TotalSeconds < 240)
        {
            double sum = 0;
            for (int i = 1; i < 8000000 && !Stop.IsCancellationRequested; i++)
            {
                sum += Math.Sqrt(i);
            }
            Volatile.Write(ref result, sum);
            Thread.Sleep((int)(150 + 120 * Math.Sin(clock.Elapsed.TotalSeconds)));
        }
    }

    public static void Finish()
    {
        Stop.Cancel();
        Task.WaitAll(workers, TimeSpan.FromSeconds(5));
        Stop.Dispose();
    }
}
'@
[RecordingWorkload]::Start()
