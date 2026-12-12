<#
.SYNOPSIS
Regenerates the original local release diagram and pipeline animation.
.DESCRIPTION
Creates deterministic PNG and GIF examples using Windows drawing APIs and a
small GIF encoder. No image download, external service or package is required.
.EXAMPLE
pwsh.exe -NoProfile -File ./New-DocumentationImage.ps1
.OUTPUTS
sample.png and motion.gif alongside this script.
.NOTES
Run on Windows. The checked-in fixtures are used by recording jobs.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing.Common
$references = @('System.Drawing.Common', 'System.Drawing.Primitives', 'System.Collections')
foreach ($name in @('System.Private.Windows.GdiPlus.dll', 'System.Private.Windows.Core.dll')) {
    $assemblyPath = Join-Path (Split-Path ([Drawing.Graphics].Assembly.Location)) $name
    if (Test-Path -LiteralPath $assemblyPath) {
        $references += $assemblyPath
    }
}
Add-Type -ReferencedAssemblies $references -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Collections.Generic;

public static class DocumentationImage {
    private static readonly Color[] Palette = {
        Color.FromArgb(12, 17, 24), Color.FromArgb(23, 35, 48),
        Color.FromArgb(100, 223, 195), Color.FromArgb(88, 166, 255),
        Color.FromArgb(246, 191, 112), Color.FromArgb(230, 238, 247),
        Color.FromArgb(140, 155, 175), Color.FromArgb(183, 165, 239)
    };

    private static Bitmap Draw(int progress) {
        var bitmap = new Bitmap(640, 280);
        using var graphics = Graphics.FromImage(bitmap);
        graphics.SmoothingMode = SmoothingMode.None;
        graphics.TextRenderingHint = System.Drawing.Text.TextRenderingHint.SingleBitPerPixelGridFit;
        graphics.Clear(Palette[0]);
        using var heading = new Font("Segoe UI", 21, FontStyle.Bold);
        using var label = new Font("Segoe UI", 12, FontStyle.Bold);
        using var detail = new Font("Segoe UI", 10);
        using var white = new SolidBrush(Palette[5]);
        using var muted = new SolidBrush(Palette[6]);
        graphics.DrawString("ATLAS / RELEASE PIPELINE", heading, white, 24, 16);
        graphics.DrawString("One image. Rendered inside your terminal.", detail, muted, 26, 56);
        string[] stages = { "BUILD", "TEST", "PACKAGE" };
        string[] descriptions = { "Compile modules", "Verify contracts", "Ready to publish" };
        for (int index = 0; index < 3; index++) {
            int left = 24 + index * 205;
            using var panel = new SolidBrush(Palette[1]);
            graphics.FillRectangle(panel, left, 100, 180, 95);
            using var accent = new SolidBrush(Palette[index + 2]);
            graphics.FillRectangle(accent, left, 100, 180, 5);
            graphics.DrawString(stages[index], label, white, left + 14, 120);
            graphics.DrawString(descriptions[index], detail, muted, left + 14, 152);
            if (index < 2) {
                graphics.DrawString(" > ", label, accent, left + 179, 132);
            }
        }
        using var track = new SolidBrush(Palette[1]);
        using var completed = new SolidBrush(Palette[2]);
        graphics.FillRectangle(track, 24, 220, 590, 14);
        graphics.FillRectangle(completed, 24, 220, Math.Max(1, 590 * progress / 100), 14);
        graphics.DrawString($"{progress}% complete", detail, white, 24, 245);
        graphics.DrawString("LOCAL FIXTURE / NO NETWORK", detail, muted, 400, 245);
        return bitmap;
    }

    public static void Generate(string root) {
        using (var diagram = Draw(100)) {
            diagram.Save(Path.Combine(root, "sample.png"), System.Drawing.Imaging.ImageFormat.Png);
        }
        using var output = new BinaryWriter(File.Create(Path.Combine(root, "motion.gif")));
        output.Write(System.Text.Encoding.ASCII.GetBytes("GIF89a"));
        output.Write((ushort)640);
        output.Write((ushort)280);
        output.Write((byte)0xF7);
        output.Write((byte)0);
        output.Write((byte)0);
        for (int index = 0; index < 256; index++) {
            Color color = Palette[index % Palette.Length];
            output.Write(color.R);
            output.Write(color.G);
            output.Write(color.B);
        }
        for (int progress = 0; progress <= 100; progress += 5) {
            output.Write(new byte[] { 0x21, 0xF9, 4, 4, 30, 0, 0, 0, 0x2C });
            output.Write((ushort)0);
            output.Write((ushort)0);
            output.Write((ushort)640);
            output.Write((ushort)280);
            output.Write((byte)0);
            output.Write((byte)8);
            var bytes = new List<byte>();
            uint buffer = 0;
            int bits = 0;
            void Emit(int code) {
                buffer |= (uint)code << bits;
                bits += 9;
                while (bits >= 8) {
                    bytes.Add((byte)buffer);
                    buffer >>= 8;
                    bits -= 8;
                }
            }
            using var frame = Draw(progress);
            int count = 0;
            Emit(256);
            for (int y = 0; y < frame.Height; y++) {
                for (int x = 0; x < frame.Width; x++) {
                    Color pixel = frame.GetPixel(x, y);
                    int closest = 0;
                    int distance = int.MaxValue;
                    for (int index = 0; index < Palette.Length; index++) {
                        Color color = Palette[index];
                        int current = Math.Abs(pixel.R - color.R) + Math.Abs(pixel.G - color.G) + Math.Abs(pixel.B - color.B);
                        if (current < distance) {
                            closest = index;
                            distance = current;
                        }
                    }
                    Emit(closest);
                    if (++count == 200) {
                        Emit(256);
                        count = 0;
                    }
                }
            }
            Emit(257);
            if (bits > 0) {
                bytes.Add((byte)buffer);
            }
            for (int offset = 0; offset < bytes.Count; offset += 255) {
                int length = Math.Min(255, bytes.Count - offset);
                output.Write((byte)length);
                output.Write(bytes.GetRange(offset, length).ToArray());
            }
            output.Write((byte)0);
        }
        output.Write((byte)0x3B);
    }
}
'@
[DocumentationImage]::Generate($PSScriptRoot)
