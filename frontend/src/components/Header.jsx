import React from 'react';
import { MapPin, Navigation, Activity, Calendar, History, RotateCcw } from 'lucide-react';

export const Header = ({
  talukas,
  selectedTaluka,
  onTalukaChange,
  onLocateUser,
  isLocating,
  locationStatus,
  selectedDate,
  onDateChange
}) => {
  return (
    <header className="header-container">
      <div className="header-brand">
        <div className="brand-icon-box">
          <Activity size={24} />
        </div>
        <div className="header-title-box">
          <div className="brand-row">
            <h1 className="header-title">SAHAAY</h1>
            <span className="tech-pill">DISASTER PREDICTION SYSTEM</span>
          </div>
          <span className="header-subtitle">
            Smart Flood Risk Prediction & Emergency Response Platform (Ratnagiri District)
          </span>
        </div>
      </div>

      <div className="header-controls">
        {/* Date Selector for Historical Weather & ML Prediction */}
        <div className="date-picker-wrapper">
          <Calendar size={18} className="date-icon" />
          <input
            type="date"
            className="date-input"
            value={selectedDate || ''}
            onChange={(e) => onDateChange(e.target.value)}
            title="Select date to test historical weather & ML prediction"
          />
          {selectedDate ? (
            <button
              className="btn-live-mode"
              onClick={() => onDateChange('')}
              title="Reset to Live Forecast Mode"
            >
              <RotateCcw size={14} />
              <span>LIVE MODE</span>
            </button>
          ) : (
            <button
              className="btn-flood-preset"
              onClick={() => onDateChange('2021-07-21')}
              title="Test 21st July 2021 (Major Maharashtra Flood Event)"
            >
              <History size={14} />
              <span>21 JUL 2021 FLOOD</span>
            </button>
          )}
        </div>

        {/* Auto-locate Button */}
        <div className="location-btn-wrapper">
          <button
            className={`btn-locate ${isLocating ? 'locating' : ''}`}
            onClick={onLocateUser}
            title="Auto-detect nearest taluka via Geolocation"
            disabled={isLocating}
          >
            <Navigation size={15} className={isLocating ? 'animate-spin' : ''} />
            <span>{isLocating ? 'LOCATING...' : 'AUTO-LOCATE'}</span>
          </button>
          {locationStatus && (
            <span className="tech-pill subtle" title={locationStatus}>
              {locationStatus}
            </span>
          )}
        </div>

        {/* Taluka Selector */}
        <div className="select-wrapper">
          <MapPin size={18} className="select-icon" />
          <select
            id="taluka-select"
            className="taluka-dropdown"
            value={selectedTaluka}
            onChange={(e) => onTalukaChange(e.target.value)}
          >
            {talukas.map((t) => (
              <option key={t.name} value={t.name}>
                {t.name.toUpperCase()} TALUKA
              </option>
            ))}
          </select>
        </div>
      </div>
    </header>
  );
};
