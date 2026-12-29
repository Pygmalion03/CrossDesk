namespace CrossDesk.Core;

public readonly record struct ScreenRect(int Left, int Top, int Width, int Height)
{
    public int Right => Left + Width;
    public int Bottom => Top + Height;
    public int CenterX => Left + Width / 2;
    public int CenterY => Top + Height / 2;
    public bool IsEmpty => Width <= 0 || Height <= 0;
}

public static class KvmGeometry
{
    public static ushort ComputeNormY(int y, int top, int height)
    {
        if (height <= 1)
        {
            return 0;
        }

        double ratio = (double)(y - top) / (height - 1);
        double clamped = Math.Clamp(ratio, 0.0, 1.0);
        return (ushort)Math.Round(clamped * 65535.0, MidpointRounding.AwayFromZero);
    }

    public static (bool Crossed, byte EntryEdge, ushort NormY) EvaluateEdgeCrossing(
        int cursorX,
        int cursorY,
        ScreenRect primaryRect,
        bool dualMode,
        bool sharedOnRight,
        int cornerSize)
    {
        if (primaryRect.IsEmpty)
        {
            return (false, 0, 0);
        }

        if (cursorY < primaryRect.Top || cursorY >= primaryRect.Bottom)
        {
            return (false, 0, 0);
        }

        int guard = Math.Max(0, cornerSize);
        if (guard > 0)
        {
            int distFromTop = cursorY - primaryRect.Top;
            int distFromBottom = (primaryRect.Bottom - 1) - cursorY;
            if (distFromTop < guard || distFromBottom < guard)
            {
                return (false, 0, 0);
            }
        }

        bool hitRight = cursorX >= primaryRect.Right - 1;
        bool hitLeft = cursorX <= primaryRect.Left;

        if (!sharedOnRight)
        {
            // Default topology: [Shared Monitor (Left)] [Windows Primary (Center)] [MacBook (Right)]
            if (hitRight)
            {
                return (true, KvmEntryEdges.FromWindowsRight, ComputeNormY(cursorY, primaryRect.Top, primaryRect.Height));
            }
            if (!dualMode && hitLeft)
            {
                return (true, KvmEntryEdges.FromWindowsLeft, ComputeNormY(cursorY, primaryRect.Top, primaryRect.Height));
            }
            return (false, 0, 0);
        }

        // Mirrored topology: [MacBook (Left)] [Windows Primary (Center)] [Shared Monitor (Right)]
        if (hitLeft)
        {
            return (true, KvmEntryEdges.FromWindowsRight, ComputeNormY(cursorY, primaryRect.Top, primaryRect.Height));
        }
        if (!dualMode && hitRight)
        {
            return (true, KvmEntryEdges.FromWindowsLeft, ComputeNormY(cursorY, primaryRect.Top, primaryRect.Height));
        }

        return (false, 0, 0);
    }

    public static (int X, int Y) ComputeReturnPosition(
        byte exitEdge,
        ushort normY,
        ScreenRect primaryRect,
        bool sharedOnRight)
    {
        if (primaryRect.IsEmpty)
        {
            return (0, 0);
        }

        int minX = primaryRect.Left;
        int maxX = primaryRect.Right - 1;
        int minY = primaryRect.Top;
        int maxY = primaryRect.Bottom - 1;

        bool returnOnRightEdge = !sharedOnRight
            ? exitEdge == KvmExitEdges.FromMacBuiltInLeft
            : exitEdge == KvmExitEdges.FromMacSharedRight;

        int rawX = returnOnRightEdge ? (primaryRect.Right - 3) : (primaryRect.Left + 3);
        int x = Math.Clamp(rawX, minX, maxX);

        double spanY = Math.Max(0, primaryRect.Height - 1);
        int rawY = primaryRect.Top + (int)Math.Round((normY / 65535.0) * spanY, MidpointRounding.AwayFromZero);
        int y = Math.Clamp(rawY, minY, maxY);

        return (x, y);
    }
}
