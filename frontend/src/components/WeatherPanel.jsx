import React from 'react';
import { CloudRain, Droplets, Thermometer, Wind } from 'lucide-react';

export const WeatherPanel = ({ weatherData, loading }) => {
  const current = weatherData?.current || {};
  const rainfall = current.rainfall_24h ?? 0;
  const humidity = current.humidity ?? 0;
  const temperature = current.temperature ?? 0;
  const windSpeed = current.wind_speed ?? 0;

  return (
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
  );
};
