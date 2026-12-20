// Observe Windows' connected-device list alongside passive advertisements.
// Keep addresses in memory for matching. No GATT calls or device identifiers in logs.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.Advertisement;
using Windows.Devices.Enumeration;

class WatchHandy
{
    const string Address = "System.Devices.Aep.DeviceAddress";
    static readonly Guid Service = new Guid("77834d26-40f7-11ee-be56-0242ac120002");
    static readonly Stopwatch Clock = Stopwatch.StartNew();
    static readonly object Gate = new object();
    static readonly HashSet<string> Targets = new HashSet<string>();
    static readonly Dictionary<string, string> Connected = new Dictionary<string, string>();
    static long last = -1;
    static int packets, errors;

    static void Log(string text)
    {
        Console.WriteLine("{0:HH:mm:ss.fff} +{1} ms {2}", DateTime.Now, Clock.ElapsedMilliseconds, text);
    }

    static void Status(string change, string address)
    {
        Log((Targets.Contains(address) ? "Handy" : "Unmatched BLE") + " " + change +
            ", total connected " + Connected.Count);
    }

    static void Main(string[] args)
    {
        int seconds = int.Parse(args[0]);
        var radio = new BluetoothLEAdvertisementWatcher();
        radio.ScanningMode = BluetoothLEScanningMode.Passive;
        radio.Received += (sender, e) =>
        {
            lock (Gate)
            {
                try
                {
                    if (!e.Advertisement.ServiceUuids.Contains(Service)) return;
                    string address = e.BluetoothAddress.ToString("X12");
                    if (Targets.Add(address)) Log("Handy service seen");
                    long now = Clock.ElapsedMilliseconds;
                    if (last >= 0 && now - last > 1000)
                        Log("Service advertisements resumed after " + (now - last) + " ms");
                    last = now;
                    packets++;
                }
                catch (Exception) { errors++; }
            }
        };
        var devices = DeviceInformation.CreateWatcher(
            BluetoothLEDevice.GetDeviceSelectorFromConnectionStatus(BluetoothConnectionStatus.Connected),
            new string[] { Address }, DeviceInformationKind.AssociationEndpoint);
        devices.Added += (sender, d) =>
        {
            lock (Gate)
            {
                object value;
                string address = d.Properties.TryGetValue(Address, out value)
                    ? Convert.ToString(value).Replace(":", "").Replace("-", "").ToUpperInvariant() : "";
                Connected[d.Id] = address;
                Status("added", address);
            }
        };
        devices.Removed += (sender, d) =>
        {
            lock (Gate)
            {
                string address;
                if (!Connected.TryGetValue(d.Id, out address)) return;
                Connected.Remove(d.Id);
                Status("removed", address);
            }
        };
        devices.Updated += (sender, d) => { };
        devices.EnumerationCompleted += (sender, e) => { lock (Gate) Log("Initial enumeration complete"); };
        devices.Stopped += (sender, e) => { };
        Log("Starting passive observation");
        radio.Start();
        devices.Start();
        try
        {
            for (int i = 1; i <= seconds; i++)
            {
                Thread.Sleep(1000);
                if (i % 5 == 0 || i == seconds)
                {
                    lock (Gate) Log("Handy devices " + Targets.Count + ", service packets " + packets +
                        ", connected BLE devices " + Connected.Count + ", errors " + errors);
                }
            }
        }
        finally
        {
            devices.Stop();
            radio.Stop();
        }
    }
}
