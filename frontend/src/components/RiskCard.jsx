import React from 'react';
import { Activity, ShieldAlert, ShieldCheck, CheckCircle2 } from 'lucide-react';

export const RiskCard = ({ riskData, weatherData, loading, talukaName, selectedTaluka }) => {
  const activeTaluka = (talukaName || selectedTaluka || 'Ratnagiri').toUpperCase();
  const riskLevel = riskData?.risk_level || 'Low';
  const probability = riskData?.probability ?? 0;
  const isStaleWeather = Boolean(weatherData?.stale);
  const isCachedWeather = Boolean(weatherData?.cached);
  const feedBadge = isStaleWeather
    ? { label: 'Stale Feed', bg: '#fef3c7', color: '#92400e', border: '#fcd34d' }
    : isCachedWeather
      ? { label: 'Cached Weather Feed', bg: '#e0f2fe', color: '#0369a1', border: '#bae6fd' }
      : { label: 'Live Weather & ML Feed', bg: '#ecfdf5', color: '#047857', border: '#a7f3d0' };

  const getRiskDetails = () => {
    switch (riskLevel) {
      case 'High':
        return {
          badgeClass: 'badge-high',
          icon: <ShieldAlert size={22} />,
          textClass: 'text-high',
          barColor: '#ef4444',
          title: 'High Flood Risk',
          desc: 'Elevated river discharge and intense precipitation indicate high risk of localized flooding. Low-lying residents should prepare for precautionary relocation.'
        };
      case 'Medium':
        return {
          badgeClass: 'badge-medium',
          icon: <Activity size={22} />,
          textClass: 'text-medium',
          barColor: '#f59e0b',
          title: 'Moderate Flood Alert',
          desc: 'Elevated ground saturation and rising stream levels. Exercise heightened caution near riverbanks and culverts.'
        };
      default:
        return {
          badgeClass: 'badge-low',
          icon: <ShieldCheck size={22} />,
          textClass: 'text-low',
          barColor: '#22c55e',
          title: 'Safe River Conditions',
          desc: 'Precipitation, soil absorption, and river discharge are currently within safe thresholds. No immediate flood threat detected.'
        };
    }
  };

  const details = getRiskDetails();

  return (
    <div className="risk-card" aria-labelledby="risk-card-heading">
      <div className="risk-card-header">
        <div>
          <div className="risk-subtitle-row">
            <span className="card-subtitle">Automated Flood Risk Assessment</span>
            <span
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.3rem',
                fontSize: '0.68rem',
                fontWeight: '700',
                color: feedBadge.color,
                background: feedBadge.bg,
                border: `1px solid ${feedBadge.border}`,
                padding: '0.15rem 0.45rem',
                borderRadius: '4px'
              }}
            >
              <CheckCircle2 size={11} />
              <span>{feedBadge.label}</span>
            </span>
          </div>
          <h2 id="risk-card-heading" className="risk-card-title">
            {activeTaluka} Flood Risk Level
          </h2>
        </div>
        <div className={`risk-badge ${details.badgeClass}`} role="status">
          {details.icon}
          <span>{loading ? 'Analyzing...' : `${riskLevel} Risk`}</span>
        </div>
      </div>

      <div className="risk-metric-body">
        <div className="prob-display font-numeric">
          <span className={`prob-value ${details.textClass}`}>
            {loading ? '--' : `${probability}%`}
          </span>
          <span className="prob-label">Estimated Flood Probability</span>
        </div>

        <div className="gauge-container" role="progressbar" aria-valuenow={probability} aria-valuemin="0" aria-valuemax="100">
          <div className="gauge-track">
            <div
              className="gauge-fill"
              style={{
                width: loading ? '0%' : `${Math.min(100, Math.max(4, probability))}%`,
                backgroundColor: details.barColor,
                boxShadow: `0 0 12px ${details.barColor}`
              }}
            />
          </div>
          <div className="gauge-labels">
            <span>0% (Safe)</span>
            <span>35% (Advisory)</span>
            <span>70% (Critical)</span>
            <span>100%</span>
          </div>
        </div>
      </div>

      <div className="risk-footer-meta">
        <p className="risk-description">
          {details.desc}
        </p>
        <div style={{ fontSize: '0.72rem', color: '#64748b', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
          <span>ℹ️ Evaluated against 72-hour rainfall forecasts and upstream river gauges.</span>
        </div>
      </div>
    </div>
  );
};
