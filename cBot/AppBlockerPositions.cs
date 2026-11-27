using System;
using System.IO;
using System.Linq;
using cAlgo.API;

namespace cAlgo.Robots
{
    // Writes how many positions are open on this account, and how many trades closed today, so App Blocker can read them.
    // Adelaide time zone, so "today" matches the laptop's clock and History close times are in local time.
    [Robot(AccessRights = AccessRights.None, TimeZone = TimeZones.CenAustraliaStandardTime)]
    public class AppBlockerPositions : Robot
    {
        protected override void OnStart()
        {
            // Report straight away when a trade closes, so the trade limit doesn't wait for the timer.
            Positions.Closed += _ => Report();
            Report();
            Timer.Start(TimeSpan.FromSeconds(30));
        }

        protected override void OnTimer()
        {
            Report();
        }

        private void Report()
        {
            Write($"positions-{Account.Number}.txt", Positions.Count.ToString());

            // One trade per position, counted on the day it closed. A partial close and the final close count once.
            var today = Server.Time.Date;
            var closedToday = History.Where(h => h.ClosingTime.Date == today).Select(h => h.PositionId).Distinct().Count();
            Write($"trades-{Account.Number}.txt", $"{today:yyyy-MM-dd} {closedToday}");
        }

        private void Write(string name, string text)
        {
            try
            {
                System.IO.File.WriteAllText(name, text);
            }
            catch (IOException e)
            {
                // OneDrive can lock the file for a moment. The next report tries again.
                Print(e.Message);
            }
        }
    }
}
