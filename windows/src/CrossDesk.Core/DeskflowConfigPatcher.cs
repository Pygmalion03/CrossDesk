using System.Text.RegularExpressions;

namespace CrossDesk.Core;

public static class DeskflowConfigPatcher
{
    private static readonly Regex InterfaceLineRegex = new(@"(?m)^interface=[^\r\n]*", RegexOptions.Compiled);
    private static readonly Regex IniComputerSectionRegex = new(@"^\[computer_(.+)\]$", RegexOptions.Compiled);

    public static int ComputeBuiltInEdgePercent(int macBuiltInLogicalHeight, int sharedLogicalHeight)
    {
        if (macBuiltInLogicalHeight <= 0 || sharedLogicalHeight <= 0)
        {
            return 100;
        }
        int maxHeight = Math.Max(macBuiltInLogicalHeight, sharedLogicalHeight);
        double pct = (double)macBuiltInLogicalHeight / maxHeight * 100.0;
        int rounded = (int)Math.Round(pct, MidpointRounding.AwayFromZero);
        return Math.Clamp(rounded, 10, 100);
    }

    public static string BuildLinksSection(DeskProfile profile, bool dualMode)
    {
        ArgumentNullException.ThrowIfNull(profile);

        string win = string.IsNullOrWhiteSpace(profile.Kvm.WindowsScreenName)
            ? "WinDesktop"
            : profile.Kvm.WindowsScreenName.Trim();
        string mac = string.IsNullOrWhiteSpace(profile.Kvm.MacScreenName)
            ? "MacBook"
            : profile.Kvm.MacScreenName.Trim();
        bool sharedOnRight = string.Equals(
            profile.Displays.SharedMonitor.PositionInDualMode?.Trim(),
            "right",
            StringComparison.OrdinalIgnoreCase);

        if (dualMode)
        {
            if (sharedOnRight)
            {
                return $"section: links\n    {win}:\n        left = {mac}\n    {mac}:\n        right = {win}\nend";
            }
            return $"section: links\n    {win}:\n        right = {mac}\n    {mac}:\n        left = {win}\nend";
        }

        int builtInRatio = ComputeBuiltInEdgePercent(
            profile.Displays.SharedMonitor.MacBuiltInLogicalHeight,
            profile.Displays.SharedMonitor.SharedLogicalHeight);

        if (sharedOnRight)
        {
            // Physical order: [MacBook] [Windows Primary] [Shared Monitor (Mac)]
            return
                $"section: links\n" +
                $"    {win}:\n" +
                $"        right = {mac}(0,100)\n" +
                $"        left(0,100) = {mac}(0,{builtInRatio})\n" +
                $"    {mac}:\n" +
                $"        right(0,{builtInRatio}) = {win}(0,100)\n" +
                $"        left(0,100) = {win}(0,100)\n" +
                $"end";
        }

        // Physical order: [Shared Monitor (Mac)] [Windows Primary] [MacBook]
        return
            $"section: links\n" +
            $"    {win}:\n" +
            $"        left = {mac}(0,100)\n" +
            $"        right(0,100) = {mac}(0,{builtInRatio})\n" +
            $"    {mac}:\n" +
            $"        left(0,{builtInRatio}) = {win}(0,100)\n" +
            $"        right(0,100) = {win}(0,100)\n" +
            $"end";
    }

    public static string PatchOptionsSection(string optionsSection, DeskProfile profile)
    {
        ArgumentNullException.ThrowIfNull(optionsSection);
        ArgumentNullException.ThrowIfNull(profile);

        int delay = Math.Clamp(profile.Kvm.SwitchDelayMs, 0, 2000);
        int cornerSize = Math.Clamp(profile.Kvm.SwitchCornerSize, 0, 256);

        var lines = optionsSection
            .Replace("\r\n", "\n")
            .Replace("\r", "\n")
            .Split('\n')
            .Where(line =>
            {
                string trimmed = line.Trim();
                return !trimmed.StartsWith("keystroke(control+alt+f)", StringComparison.OrdinalIgnoreCase)
                    && !trimmed.StartsWith("keystroke(control+alt+m)", StringComparison.OrdinalIgnoreCase);
            })
            .ToList();

        int endIndex = lines.FindLastIndex(l => l.Trim() == "end");
        if (endIndex < 0)
        {
            return optionsSection;
        }

        bool foundDelay = false;
        bool foundCorners = false;
        bool foundCornerSize = false;

        for (int i = 0; i < endIndex; i++)
        {
            string trimmed = lines[i].Trim();
            if (trimmed.StartsWith("switchDelay", StringComparison.OrdinalIgnoreCase))
            {
                lines[i] = $"    switchDelay = {delay}";
                foundDelay = true;
            }
            else if (trimmed.StartsWith("switchCorners", StringComparison.OrdinalIgnoreCase))
            {
                foundCorners = true;
            }
            else if (trimmed.StartsWith("switchCornerSize", StringComparison.OrdinalIgnoreCase))
            {
                lines[i] = $"    switchCornerSize = {cornerSize}";
                foundCornerSize = true;
            }
        }

        if (!foundDelay)
        {
            lines.Insert(endIndex++, $"    switchDelay = {delay}");
        }
        if (!foundCorners)
        {
            lines.Insert(endIndex++, "    switchCorners = +top-left +top-right");
        }
        if (!foundCornerSize)
        {
            lines.Insert(endIndex++, $"    switchCornerSize = {cornerSize}");
        }

        return string.Join("\n", lines);
    }

    public static string PatchHomeConfig(string existingContent, DeskProfile profile, bool dualMode)
    {
        ArgumentNullException.ThrowIfNull(existingContent);
        ArgumentNullException.ThrowIfNull(profile);

        string normalized = existingContent.Replace("\r\n", "\n").Replace("\r", "\n");
        int optionsStart = normalized.IndexOf("section: options", StringComparison.Ordinal);
        if (optionsStart < 0)
        {
            throw new InvalidDataException("Deskflow home configuration is missing 'section: options'.");
        }

        string linksBlock = BuildLinksSection(profile, dualMode);
        string patchedOptions = PatchOptionsSection(normalized.Substring(optionsStart), profile);

        int linksStart = normalized.IndexOf("section: links", StringComparison.Ordinal);
        if (linksStart >= 0 && linksStart < optionsStart)
        {
            string beforeLinks = normalized.Substring(0, linksStart).TrimEnd('\n');
            if (string.IsNullOrWhiteSpace(beforeLinks))
            {
                return linksBlock + "\n" + patchedOptions;
            }
            return beforeLinks + "\n" + linksBlock + "\n" + patchedOptions;
        }

        string prefix = normalized.Substring(0, optionsStart).TrimEnd('\n');
        if (string.IsNullOrWhiteSpace(prefix))
        {
            return linksBlock + "\n" + patchedOptions;
        }
        return prefix + "\n" + linksBlock + "\n" + patchedOptions;
    }

    public static void EnsureTlsEnforced(string iniContent)
    {
        if (string.IsNullOrEmpty(iniContent)
            || !iniContent.Contains("tlsEnabled=true", StringComparison.Ordinal)
            || !iniContent.Contains("checkPeerFingerprints=true", StringComparison.Ordinal))
        {
            throw new InvalidDataException("Deskflow TLS enforcement (tlsEnabled=true and checkPeerFingerprints=true) is missing.");
        }
    }

    public static string PatchInterface(string iniContent, string ipv4Address)
    {
        EnsureTlsEnforced(iniContent);
        if (InterfaceLineRegex.Matches(iniContent).Count != 1)
        {
            throw new InvalidDataException("Deskflow configuration must contain exactly one 'interface=' entry.");
        }
        return InterfaceLineRegex.Replace(iniContent, "interface=" + ipv4Address);
    }

    public static string PatchCorners(string iniContent, DeskProfile profile)
    {
        ArgumentNullException.ThrowIfNull(profile);
        EnsureTlsEnforced(iniContent);

        int cornerSize = Math.Clamp(profile.Kvm.SwitchCornerSize, 0, 256);
        var cornerSettings = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["switchCornerTopLeft"] = "true",
            ["switchCornerTopRight"] = "true",
            ["switchCornerSize"] = cornerSize.ToString()
        };

        string winName = string.IsNullOrWhiteSpace(profile.Kvm.WindowsScreenName)
            ? "WinDesktop"
            : profile.Kvm.WindowsScreenName.Trim();
        string macName = string.IsNullOrWhiteSpace(profile.Kvm.MacScreenName)
            ? "MacBook"
            : profile.Kvm.MacScreenName.Trim();
        string winSection = $"[computer_{winName}]";
        string macSection = $"[computer_{macName}]";

        string updated = SetIniKeysInSection(iniContent, winSection, cornerSettings);
        updated = SetIniKeysInSection(updated, macSection, cornerSettings);
        return updated;
    }

    public static string PatchMacModifierSwap(string iniContent, DeskProfile profile, bool swapCtrlCmd)
    {
        ArgumentNullException.ThrowIfNull(profile);
        EnsureTlsEnforced(iniContent);

        var modSettings = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["modifierCtrl"] = swapCtrlCmd ? "super" : "ctrl",
            ["modifierSuper"] = swapCtrlCmd ? "ctrl" : "super"
        };

        string macName = string.IsNullOrWhiteSpace(profile.Kvm.MacScreenName)
            ? "MacBook"
            : profile.Kvm.MacScreenName.Trim();
        string macSection = $"[computer_{macName}]";
        return SetIniKeysInSection(iniContent, macSection, modSettings);
    }

    public static string SetIniKeysInSection(string content, string sectionHeader, IDictionary<string, string> updates)
    {
        string normalized = content.Replace("\r\n", "\n");
        var lines = normalized.Split('\n').ToList();
        int start = lines.FindIndex(line => line.Trim().Equals(sectionHeader, StringComparison.Ordinal));
        if (start < 0)
        {
            return content;
        }

        int end = start + 1;
        while (end < lines.Count && !lines[end].TrimStart().StartsWith('['))
        {
            end++;
        }

        var remaining = new Dictionary<string, string>(updates, StringComparer.OrdinalIgnoreCase);
        for (int i = start + 1; i < end; i++)
        {
            int eq = lines[i].IndexOf('=');
            if (eq <= 0)
            {
                continue;
            }
            string key = lines[i].Substring(0, eq).Trim();
            if (remaining.TryGetValue(key, out string? value))
            {
                lines[i] = key + "=" + value;
                remaining.Remove(key);
            }
        }

        int insertAt = end;
        while (insertAt > start + 1 && string.IsNullOrWhiteSpace(lines[insertAt - 1]))
        {
            insertAt--;
        }

        foreach (var kv in remaining)
        {
            lines.Insert(insertAt++, kv.Key + "=" + kv.Value);
        }

        return string.Join("\n", lines);
    }

    public static List<string> ParseConfiguredScreens(string? iniContent, string? homeConfContent)
    {
        var screens = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        void AddScreen(string candidate)
        {
            string trimmed = candidate.Trim();
            if (!string.IsNullOrEmpty(trimmed) && seen.Add(trimmed))
            {
                screens.Add(trimmed);
            }
        }

        if (!string.IsNullOrWhiteSpace(iniContent))
        {
            foreach (string rawLine in iniContent.Replace("\r\n", "\n").Split('\n'))
            {
                var match = IniComputerSectionRegex.Match(rawLine.Trim());
                if (match.Success)
                {
                    AddScreen(match.Groups[1].Value);
                }
            }
        }

        if (!string.IsNullOrWhiteSpace(homeConfContent))
        {
            bool inScreensOrLinks = false;
            foreach (string rawLine in homeConfContent.Replace("\r\n", "\n").Split('\n'))
            {
                string trimmed = rawLine.Trim();
                if (trimmed.Equals("section: screens", StringComparison.OrdinalIgnoreCase)
                    || trimmed.Equals("section: links", StringComparison.OrdinalIgnoreCase))
                {
                    inScreensOrLinks = true;
                    continue;
                }
                if (trimmed.Equals("end", StringComparison.OrdinalIgnoreCase))
                {
                    inScreensOrLinks = false;
                    continue;
                }
                if (inScreensOrLinks && trimmed.EndsWith(':') && !trimmed.Contains('='))
                {
                    AddScreen(trimmed.TrimEnd(':'));
                }
            }
        }

        return screens;
    }
}
