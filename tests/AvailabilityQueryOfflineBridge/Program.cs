using Microsoft.Xrm.Sdk;
using os_sr_avqg;

internal static partial class Program
{
    private static readonly Guid IntegrationUser = Guid.Parse("11111111-2222-3333-4444-555555555555");
    private static readonly Guid BsoUser = Guid.Parse("aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee");
    private static readonly Guid SecurityOrganization = Guid.Parse("55555555-6666-7777-8888-999999999999");
    private static readonly Guid SecurityRole = Guid.Parse("66666666-7777-8888-9999-aaaaaaaaaaaa");
    private static readonly Guid SecurityLocation = Guid.Parse("33333333-4444-5555-6666-777777777777");
    private static int assertions;

    private static int Main(string[] args)
    {
        if (args.Length != 1) return 2;
        if (args[0] == "--calendar-bridge") return RunCalendarBridge();
        if (args[0] == "--transport-test")
        {
            TestBookingTransport();
            Console.WriteLine("Booking transport assertions passed.");
            return 0;
        }
        return 2;
    }

    private static Dictionary<string, string> ConfigurationSource() => new()
    {
        ["os_sr_avq_bhrs"] = "{\"friday\":{\"opens\":\"10:00\",\"closes\":\"16:00\"},\"monday\":{\"opens\":\"09:00\",\"closes\":\"17:00\"}}",
        ["os_sr_avq_durs"] = "30,60,90",
        ["os_sr_avq_lead"] = "45",
        ["os_sr_avq_hzn"] = "60",
        ["os_sr_avq_exp"] = "12",
        ["os_sr_avq_dom"] = "example.invalid,calendar.invalid",
        ["os_sr_avq_maxc"] = "25"
    };

    private static void Equal<T>(T expected, T actual, string description)
    {
        assertions++;
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
            throw new InvalidOperationException(description);
    }
}
