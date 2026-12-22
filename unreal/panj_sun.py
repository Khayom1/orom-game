#!/usr/bin/env python3
"""Freeze Panj's spring-equinox-day sun at 14:00 Tajikistan civil time.

Coordinates follow the OROM route endpoint (game/yozgand/route.json: to_lonlat).
Solar ephemeris: https://aa.usno.navy.mil/faq/sun_approx
Spring equinox date: https://aa.usno.navy.mil/calculated/seasons?year=2026&tz=0
Angles are geometric (no atmosphere-dependent refraction correction).
"""
from datetime import datetime, timedelta, timezone
from math import asin, atan, atan2, cos, degrees, radians, sin, tan
from typing import NamedTuple

PANJ_LAT_DEG = 37.24230
PANJ_LON_DEG = 69.09471
OROM_GRID_MERIDIAN_DEG = 69.0  # EPSG:32642 (UTM zone 42N).
DUSHANBE = timezone(timedelta(hours=5), "Asia/Dushanbe")
FROZEN_LOCAL = datetime(2026, 3, 20, 14, 0, tzinfo=DUSHANBE)
J2000_UTC = datetime(2000, 1, 1, 12, 0, tzinfo=timezone.utc)


class SunAngles(NamedTuple):
    true_azimuth_deg: float
    elevation_deg: float
    grid_convergence_deg: float

    @property
    def grid_azimuth_deg(self) -> float:
        return (self.true_azimuth_deg - self.grid_convergence_deg) % 360.0

    @property
    def light_yaw_deg(self) -> float:
        """UE +X grid-north, +Y grid-east: ray travels away from the sun."""
        return (self.grid_azimuth_deg + 180.0) % 360.0

    @property
    def light_pitch_deg(self) -> float:
        return -self.elevation_deg


def angles(at: datetime, lat_deg: float, lon_deg: float) -> SunAngles:
    """USNO low-dependency geometric Sun: topocentric direction sans tiny parallax."""
    if at.utcoffset() is None:
        raise ValueError("solar snapshot requires an explicitly offset civil time")
    utc = at.astimezone(timezone.utc)
    d = (utc - J2000_UTC).total_seconds() / 86400.0
    anomaly = radians((357.529 + 0.98560028 * d) % 360.0)
    mean_lon = (280.459 + 0.98564736 * d) % 360.0
    ecl = radians((mean_lon + 1.915 * sin(anomaly) + 0.020 * sin(2.0 * anomaly)) % 360.0)
    obliquity = radians(23.439 - 0.00000036 * d)
    ra = degrees(atan2(cos(obliquity) * sin(ecl), cos(ecl))) % 360.0
    dec = asin(sin(obliquity) * sin(ecl))
    eqtime_deg = (mean_lon - ra + 180.0) % 360.0 - 180.0
    utc_min = (utc - utc.replace(hour=0, minute=0, second=0, microsecond=0)).total_seconds() / 60.0
    ha = radians((lon_deg + utc_min * 0.25 + eqtime_deg) % 360.0 - 180.0)
    phi = radians(lat_deg)
    east = -cos(dec) * sin(ha)
    north = cos(phi) * sin(dec) - sin(phi) * cos(dec) * cos(ha)
    up = sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(ha)
    # Spherical UTM convergence is accurate here because the zone's central
    # meridian is within 0.10°. Render relative to world/grid north, not road yaw.
    convergence = atan(tan(radians(lon_deg - OROM_GRID_MERIDIAN_DEG)) * sin(phi))
    return SunAngles(degrees(atan2(east, north)) % 360.0, degrees(asin(up)), degrees(convergence))


def snapshot() -> SunAngles:
    return angles(FROZEN_LOCAL, PANJ_LAT_DEG, PANJ_LON_DEG)


if __name__ == "__main__":
    s = snapshot()
    print(
        f"Panj sunlight frozen: {FROZEN_LOCAL.isoformat()} Asia/Dushanbe | "
        f"true sun az={s.true_azimuth_deg:.4f}°, el={s.elevation_deg:.4f}° | "
        f"UE light yaw={s.light_yaw_deg:.4f}°, pitch={s.light_pitch_deg:.4f}°"
    )
