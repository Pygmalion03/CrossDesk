using System.Net;
using System.Net.Sockets;

namespace CrossDesk.Core;

public static class LanPolicy
{
    public static bool IsPrivate(IPAddress? address)
    {
        if (address is null || address.AddressFamily != AddressFamily.InterNetwork)
        {
            return false;
        }

        byte[] bytes = address.GetAddressBytes();
        return bytes[0] == 10
            || (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31)
            || (bytes[0] == 192 && bytes[1] == 168);
    }

    public static bool IsValidMask(IPAddress? mask)
    {
        if (mask is null || mask.AddressFamily != AddressFamily.InterNetwork)
        {
            return false;
        }

        byte[] bytes = mask.GetAddressBytes();
        uint value = ((uint)bytes[0] << 24)
            | ((uint)bytes[1] << 16)
            | ((uint)bytes[2] << 8)
            | bytes[3];

        if (value == 0)
        {
            return false;
        }

        uint inverted = ~value;
        return (inverted & (inverted + 1)) == 0;
    }

    public static bool Allows(IPAddress localAddress, IPAddress subnetMask, IPAddress? peerAddress)
    {
        if (!IsPrivate(localAddress) || !IsPrivate(peerAddress) || !IsValidMask(subnetMask))
        {
            return false;
        }

        if (localAddress.Equals(peerAddress))
        {
            return false;
        }

        byte[] localBytes = localAddress.GetAddressBytes();
        byte[] peerBytes = peerAddress!.GetAddressBytes();
        byte[] maskBytes = subnetMask.GetAddressBytes();

        for (int i = 0; i < 4; i++)
        {
            if ((localBytes[i] & maskBytes[i]) != (peerBytes[i] & maskBytes[i]))
            {
                return false;
            }
        }

        return true;
    }
}

public sealed class LanSubnet
{
    public IPAddress Address { get; }
    public IPAddress Mask { get; }

    public LanSubnet(IPAddress address, IPAddress mask)
    {
        ArgumentNullException.ThrowIfNull(address);
        ArgumentNullException.ThrowIfNull(mask);

        if (address.AddressFamily != AddressFamily.InterNetwork)
        {
            throw new ArgumentException("Local address must be IPv4.", nameof(address));
        }
        if (mask.AddressFamily != AddressFamily.InterNetwork)
        {
            throw new ArgumentException("Subnet mask must be IPv4.", nameof(mask));
        }

        Address = address;
        Mask = mask;
    }

    public bool Allows(IPAddress? peer) => LanPolicy.Allows(Address, Mask, peer);

    public bool SameAs(LanSubnet? other) =>
        other is not null && Address.Equals(other.Address) && Mask.Equals(other.Mask);

    public override string ToString() => $"{Address}/{Mask}";
}
