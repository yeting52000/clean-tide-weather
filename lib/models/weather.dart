// 天气数据模型（页面层只跟这三个类打交道，不碰接口原始 JSON）。

class CurrentWeather {
  final DateTime time;
  final double temp;
  final double feelsLike;
  final int humidity;
  final double windSpeed;
  final int windDir;
  final int code;
  final bool isDay;

  const CurrentWeather({
    required this.time,
    required this.temp,
    required this.feelsLike,
    required this.humidity,
    required this.windSpeed,
    required this.windDir,
    required this.code,
    required this.isDay,
  });
}

class DailyWeather {
  final DateTime date;
  final int code;
  final double tMax;
  final double tMin;
  final int precipProb;
  final double windMax;
  final String sunrise;
  final String sunset;

  const DailyWeather({
    required this.date,
    required this.code,
    required this.tMax,
    required this.tMin,
    required this.precipProb,
    required this.windMax,
    required this.sunrise,
    required this.sunset,
  });
}

class HourlyWeather {
  final DateTime time;
  final double temp;
  final int code;
  final int precipProb;

  const HourlyWeather({
    required this.time,
    required this.temp,
    required this.code,
    required this.precipProb,
  });
}

class WeatherBundle {
  final CurrentWeather current;
  final List<DailyWeather> daily; // 只保留 7 天
  final List<HourlyWeather> hourly;
  final DateTime fetchedAt;

  const WeatherBundle({
    required this.current,
    required this.daily,
    required this.hourly,
    required this.fetchedAt,
  });

  /// 取某一天的逐小时数据（点开某天时用）。
  List<HourlyWeather> hoursOf(DateTime day) => hourly
      .where((h) =>
          h.time.year == day.year &&
          h.time.month == day.month &&
          h.time.day == day.day)
      .toList();
}
