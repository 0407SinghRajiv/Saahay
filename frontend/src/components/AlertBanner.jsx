import React from 'react';
import { AlertTriangle, ShieldAlert, Radio } from 'lucide-react';

export const AlertBanner = ({ riskLevel, talukaName, selectedTaluka, probability }) => {
  if (!riskLevel || riskLevel === 'Low') {
    return null; // Show only when risk is Medium or High
  }

  const name = (talukaName || selectedTaluka || 'Ratnagiri').toUpperCase();
  const probVal = probability ?? 75;
  const isHigh = riskLevel === 'High';

  return (
    <div className={`alert-banner ${isHigh ? 'alert-high' : 'alert-medium'}`}>
      <div className="alert-icon-container">
        {isHigh ? <ShieldAlert size={28} /> : <AlertTriangle size={28} />}
      </div>
      <div className="alert-content">
        <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', marginBottom: '0.25rem' }}>
          <h3 className="alert-heading">
            {isHigh ? 'CRITICAL FLOOD WARNING' : 'MODERATE FLOOD ADVISORY'} — {name}
          </h3>
          <span className="tech-pill" style={{ background: 'rgba(0,0,0,0.1)', color: 'inherit', borderColor: 'currentColor' }}>
            <Radio size={12} className="animate-pulse" /> AUTOMATED ADVISORY
          </span>
        </div>
        <p className="alert-message">
          {isHigh
            ? `High flood likelihood (${probVal}% probability) detected for ${name} based on precipitation trends and IMD threshold indicators. Emergency protocols recommended.`
            : `Elevated soil saturation and sustained rainfall (${probVal}% probability) detected for ${name}. Stay updated with real-time weather monitoring.`}
        </p>
      </div>
    </div>
  );
};
