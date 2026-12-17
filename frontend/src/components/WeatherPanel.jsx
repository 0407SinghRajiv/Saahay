import React from 'react';
import { CloudRain, Droplets, Thermometer, Wind, RefreshCw, AlertTriangle } from 'lucide-react';

const formatWeatherTime = (isoStr) => {
  if (!isoStr) return 'Not available';
  try {
    const dt = new Date(isoStr);
    if (Number.isNaN(dt.getTime())) return String(isoStr);
    return dt.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  } catch {
    return String(isoStr);
  }
};

export const WeatherPanel = ({ weatherData, loading, refreshing = false, onRefreshWeather = null }) => {
  const current = weatherData?.current || {};
  const rainfall = current.rainfall_24h ?? 0;
  const humidity = current.humidity ?? 0;
  const temperature = current.temperature ?? 0;
  const windSpeed = current.wind_speed ?? 0;

  const isStale = Boolean(weatherData?.stale);
  const isCached = Boolean(weatherData?.cached);
  const status = weatherData?.weather_status || (isStale ? 'stale' : isCached ? 'cached' : 'live');
  const updatedTime = formatWeatherTime(weatherData?.fetched_at || weatherData?.last_updated || current.time);

  const badgeStyle = isStale
    ? { bg: '#fef3c7', color: '#92400e', border: '#fcd34d', label: 'STALE (Retained)' }
    : status === 'cached'
      ? { bg: '#e0f2fe', color: '#0369a1', border: '#bae6fd', label: 'CACHED' }
      : { bg: '#dcfce7', color: '#166534', border: '#bbf7d0', label: 'LIVE' };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
      <div
        style={{
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          flexWrap: 'wrap',
          gap: '0.5rem',
          background: '#ffffff',
          border: '1px solid #e2e8f0',
          borderRadius: '8px',
          padding: '0.55rem 0.85rem'
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
          <span
            style={{
              fontSize: '0.68rem',
              fontWeight: '800',
              padding: '0.15rem 0.45rem',
              borderRadius: '4px',
              background: badgeStyle.bg,
              color: badgeStyle.color,
              border: `1px solid ${badgeStyle.border}`
            }}
          >
            {badgeStyle.label}
          </span>
          <span style={{ fontSize: '0.74rem', color: '#475569', fontWeight: '600' }}>
            Last Updated: <strong>{updatedTime}</strong>
          </span>
        </div>

        {onRefreshWeather && (
          <button
            type="button"
            onClick={onRefreshWeather}
            disabled={loading || refreshing}
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '0.35rem',
              background: '#f8fafc',
              border: '1px solid #cbd5e1',
              color: '#0f172a',
              borderRadius: '6px',
              padding: '0.3rem 0.65rem',
              fontSize: '0.74rem',
              fontWeight: '700',
              cursor: loading || refreshing ? 'not-allowed' : 'pointer',
              opacity: loading || refreshing ? 0.65 : 1
            }}
          >
            <RefreshCw size={13} className={refreshing ? 'spin' : ''} />
            <span>{refreshing ? 'Refreshing...' : 'Refresh Weather'}</span>
          </button>
        )}
      </div>

      {isStale && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: '0.45rem',
            background: '#fffbeb',
            border: '1px solid #fcd34d',
            color: '#92400e',
            borderRadius: '6px',
            padding: '0.45rem 0.75rem',
            fontSize: '0.74rem',
            fontWeight: '600'
          }}
        >
          <AlertTriangle size={14} />
          <span>
            Weather provider temporarily unreachable. Showing last successful reading from {updatedTime} (marked stale).
          </span>
        </div>
      )}

      <div className="weather-panel-grid">
        <div className="weather-card">
          <div className="card-header">
            <span className="card-label">Precipitation (24h)</span>
            <div className="icon-wrapper icon-blue">
              <CloudRain size={20} />
            </div>
          </div>
          <div className="card-value-container">
            <span className="card-value">{loading ? '--' : `${rainfall} mm`}</span>
          </div>
          <div className="card-footer-text">
            Open-Meteo 24h Cumulative
          </div>
        </div>

        <div className="weather-card">
          <div className="card-header">
            <span className="card-label">Rel. Humidity</span>
            <div className="icon-wrapper icon-teal">
              <Droplets size={20} />
            </div>
          </div>
          <div className="card-value-container">
            <span className="card-value">{loading ? '--' : `${humidity}%`}</span>
          </div>
          <div className="card-footer-text">
            Atmospheric Saturation
          </div>
        </div>

        <div className="weather-card">
          <div className="card-header">
            <span className="card-label">Air Temperature</span>
            <div className="icon-wrapper icon-amber">
              <Thermometer size={20} />
            </div>
          </div>
          <div className="card-value-container">
            <span className="card-value">{loading ? '--' : `${temperature} °C`}</span>
          </div>
          <div className="card-footer-text">
            Ambient Air Sensor
          </div>
        </div>

        <div className="weather-card">
          <div className="card-header">
            <span className="card-label">Wind Speed</span>
            <div className="icon-wrapper icon-navy">
              <Wind size={20} />
            </div>
          </div>
          <div className="card-value-container">
            <span className="card-value">{loading ? '--' : `${windSpeed} km/h`}</span>
          </div>
          <div className="card-footer-text">
            Surface Wind Velocity
          </div>
        </div>
      </div>
    </div>
  );
};
