import React from 'react';
import { Calendar, RotateCcw, AlertTriangle, CloudRain, Flame, CheckCircle2 } from 'lucide-react';

export const HISTORICAL_PRESETS = [
  {
    date: '2021-07-21',
    label: '21 JUL 2021 (Chiplun Floods - 384mm)',
    shortLabel: '21 JUL 2021 (384mm)',
    description: 'Major historic Maharashtra deluge that breached Vashishti River embankment.',
    risk: 'High',
    color: '#dc2626'
  },
  {
    date: '2021-07-22',
    label: '22 JUL 2021 (Flood Crest Day - 412mm)',
    shortLabel: '22 JUL 2021 (412mm)',
    description: 'Peak flood wave inundating Chiplun Bazar Peth and residential sectors.',
    risk: 'High',
    color: '#dc2626'
  },
  {
    date: '2023-07-19',
    label: '19 JUL 2023 (Monsoon Red Alert - 235mm)',
    shortLabel: '19 JUL 2023 (235mm)',
    description: 'Severe monsoon surge triggering District EOC early evacuation directives.',
    risk: 'High',
    color: '#ea580c'
  }
];

/**
 * High-visibility persistent banner displayed at the top of the portal
 * whenever historical simulation mode is active.
 * Guarantees that historical flood data is never mistaken for live conditions.
 */
export const SimulationDisclaimerBanner = ({
  selectedDate,
  onResetToLive,
  portalName = 'Portal',
  isAuthority = false
}) => {
  if (!selectedDate) return null;

  const activePreset = HISTORICAL_PRESETS.find((p) => p.date === selectedDate);
  const dateLabel = activePreset ? activePreset.label : selectedDate;

  return (
    <div
      className="simulation-disclaimer-banner"
      role="alert"
      aria-live="assertive"
      style={{
        background: 'linear-gradient(90deg, #7f1d1d 0%, #991b1b 50%, #7f1d1d 100%)',
        borderBottom: '3px solid #f87171',
        color: '#ffffff',
        padding: '0.65rem 1.25rem',
        boxShadow: '0 4px 14px rgba(220, 38, 38, 0.35)',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'space-between',
        flexWrap: 'wrap',
        gap: '0.75rem',
        position: 'sticky',
        top: 0,
        zIndex: 1000
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: '0.65rem', flex: 1, minWidth: '260px' }}>
        <div
          style={{
            background: '#fee2e2',
            color: '#991b1b',
            borderRadius: '50%',
            width: '28px',
            height: '28px',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            flexShrink: 0,
            animation: 'pulse 1.8s infinite'
          }}
        >
          <Flame size={16} />
        </div>
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem', flexWrap: 'wrap' }}>
            <span
              style={{
                fontSize: '0.65rem',
                fontFamily: 'var(--font-mono, monospace)',
                fontWeight: '900',
                background: '#fee2e2',
                color: '#991b1b',
                padding: '0.15rem 0.45rem',
                borderRadius: '4px',
                letterSpacing: '0.06em'
              }}
            >
              SIMULATION MODE ACTIVE
            </span>
            <strong style={{ fontSize: '0.86rem', color: '#fef2f2', letterSpacing: '0.2px' }}>
              Historical Scenario: {dateLabel}
            </strong>
          </div>
          <p style={{ margin: '0.2rem 0 0 0', fontSize: '0.74rem', color: '#fecaca', lineHeight: '1.35' }}>
            {isAuthority
              ? 'Displaying archival flood scenario for preparedness modeling. All operational field actions must be verified against live sensor feeds.'
              : 'You are viewing historical flood simulation data for study and training. This is NOT current weather or active disaster warnings.'}
          </p>
        </div>
      </div>

      <button
        type="button"
        onClick={onResetToLive}
        style={{
          background: '#ffffff',
          color: '#991b1b',
          border: 'none',
          borderRadius: '6px',
          padding: '0.45rem 0.95rem',
          fontSize: '0.78rem',
          fontWeight: '900',
          cursor: 'pointer',
          display: 'inline-flex',
          alignItems: 'center',
          gap: '0.4rem',
          boxShadow: '0 2px 6px rgba(0,0,0,0.25)',
          whiteSpace: 'nowrap',
          transition: 'transform 0.15s ease'
        }}
        title="Exit simulation and return to real-time live data"
      >
        <RotateCcw size={13} />
        <span>RETURN TO LIVE DATA</span>
      </button>
    </div>
  );
};

export const DateSelectionBar = ({
  selectedDate,
  onDateChange,
  loading = false,
  portalName = 'Portal',
  storageKey = null,
  isSimulationView = false
}) => {
  const isHistorical = Boolean(selectedDate);
  const activePreset = HISTORICAL_PRESETS.find((p) => p.date === selectedDate);
  const maxDate = new Date().toISOString().split('T')[0];

  const handleSelect = (dateStr) => {
    // Validate date format if non-empty
    if (dateStr && dateStr > maxDate) {
      alert('Future dates cannot be simulated. Please choose a historical date from the archive (e.g. 2021).');
      return;
    }

    onDateChange(dateStr);
    if (storageKey) {
      try {
        if (dateStr) {
          localStorage.setItem(storageKey, dateStr);
        } else {
          localStorage.removeItem(storageKey);
        }
      } catch {}
    }
  };

  return (
    <div
      className={`date-selection-bar ${isHistorical ? 'historical-mode' : 'live-mode'}`}
      style={{
        background: isHistorical
          ? '#fff7ed'
          : '#f8fafc',
        borderBottom: isHistorical ? '2px solid #fdba74' : '1px solid #e2e8f0',
        padding: '0.55rem 1.25rem',
        transition: 'all 0.2s ease',
        display: 'flex',
        flexWrap: 'wrap',
        alignItems: 'center',
        justifyContent: 'space-between',
        gap: '0.75rem',
        position: 'relative',
        zIndex: 30
      }}
    >
      {/* Left: Mode Indicator */}
      <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
        <div
          style={{
            background: isHistorical ? '#ea580c' : '#059669',
            color: '#ffffff',
            borderRadius: '6px',
            padding: '0.25rem 0.55rem',
            fontSize: '0.72rem',
            fontWeight: '900',
            letterSpacing: '0.4px',
            display: 'inline-flex',
            alignItems: 'center',
            gap: '0.35rem',
            boxShadow: isHistorical ? '0 2px 4px rgba(234, 88, 12, 0.25)' : 'none'
          }}
        >
          {isHistorical ? <Flame size={13} /> : <CheckCircle2 size={13} />}
          <span>{isHistorical ? 'SIMULATION SCENARIO' : 'LIVE OPERATIONAL FEED'}</span>
        </div>

        <span style={{ fontSize: '0.8rem', color: isHistorical ? '#9a3412' : '#475569', fontWeight: '700' }}>
          {isHistorical
            ? `Simulating ${activePreset ? activePreset.label : selectedDate} — Scenario Modeling`
            : `Real-Time Hydrological & Meteorological Stream (${portalName})`}
        </span>
      </div>

      {/* Middle & Right: Date Picker & Presets */}
      <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
        {/* Preset Quick Buttons */}
        <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
          {HISTORICAL_PRESETS.map((preset) => {
            const isSelected = selectedDate === preset.date;
            return (
              <button
                key={preset.date}
                type="button"
                onClick={() => handleSelect(preset.date)}
                disabled={loading}
                title={preset.description}
                style={{
                  background: isSelected ? preset.color : '#ffffff',
                  color: isSelected ? '#ffffff' : '#334155',
                  border: isSelected ? `1.5px solid ${preset.color}` : '1px solid #cbd5e1',
                  borderRadius: '5px',
                  padding: '0.3rem 0.65rem',
                  fontSize: '0.72rem',
                  fontWeight: '800',
                  cursor: 'pointer',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '0.3rem',
                  transition: 'all 0.15s ease'
                }}
              >
                <CloudRain size={12} />
                <span>{preset.shortLabel}</span>
              </button>
            );
          })}
        </div>

        {/* Custom Calendar Date Picker Input */}
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: '0.35rem',
            background: '#ffffff',
            border: isHistorical ? '1.5px solid #ea580c' : '1px solid #cbd5e1',
            borderRadius: '5px',
            padding: '0.2rem 0.5rem'
          }}
        >
          <Calendar size={14} color={isHistorical ? '#ea580c' : '#64748b'} />
          <input
            type="date"
            max={maxDate}
            min="2015-01-01"
            value={selectedDate || ''}
            onChange={(e) => handleSelect(e.target.value)}
            disabled={loading}
            title="Pick an archival date to simulate flood conditions"
            style={{
              border: 'none',
              outline: 'none',
              fontSize: '0.75rem',
              fontWeight: '700',
              color: '#0f172a',
              background: 'transparent',
              cursor: 'pointer',
              fontFamily: 'inherit'
            }}
          />
        </div>

        {/* Live Reset Button */}
        {isHistorical && (
          <button
            type="button"
            onClick={() => handleSelect('')}
            disabled={loading}
            title="Exit simulation scenario and return to live operational data"
            style={{
              background: '#059669',
              color: '#ffffff',
              border: 'none',
              borderRadius: '5px',
              padding: '0.3rem 0.75rem',
              fontSize: '0.72rem',
              fontWeight: '800',
              cursor: 'pointer',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '0.35rem',
              boxShadow: '0 2px 4px rgba(5,150,105,0.25)'
            }}
          >
            <RotateCcw size={12} />
            <span>RESET TO LIVE</span>
          </button>
        )}
      </div>
    </div>
  );
};

