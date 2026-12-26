using Microsoft.Extensions.Options;

namespace MyPublicTransit.Relay.Services;

/// <summary>
/// 서울 실시간 지하철 API를 하루(한국 시각 0시 기준)에 몇 번 불렀는지 셉니다.
/// 한도(Transit:SubwayDailyLimit)를 넘으면 더 부르지 않고 <see cref="QuotaExceededException"/>을 던집니다.
/// 캐시에 있는 응답은 세지 않습니다. 서버를 다시 시작하면 0부터 다시 셉니다.
/// </summary>
public sealed class DailyQuota(TimeProvider clock, IOptions<TransitOptions> options)
{
    private static readonly TimeSpan Kst = TimeSpan.FromHours(9);
    private readonly Lock gate = new();
    private DateOnly day;
    private int used;

    public int Limit => options.Value.SubwayDailyLimit;

    /// <summary>오늘 지금까지 부른 횟수</summary>
    public int UsedToday
    {
        get
        {
            lock (gate)
            {
                return Today() == day ? used : 0;
            }
        }
    }

    /// <summary>한 번 쓸 수 있으면 세고, 한도를 넘었으면 예외를 던집니다. 한도가 0 이하면 세기만 합니다.</summary>
    public void Take()
    {
        lock (gate)
        {
            var today = Today();
            if (today != day)
            {
                day = today;
                used = 0;
            }
            if (Limit > 0 && used >= Limit) throw new QuotaExceededException();
            used++;
        }
    }

    private DateOnly Today() => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(Kst).DateTime);
}

/// <summary>오늘 지하철 조회 한도를 다 썼을 때</summary>
public sealed class QuotaExceededException() : Exception("오늘 지하철 조회 한도를 다 썼어요. 한국 시각 0시에 다시 열려요.");
