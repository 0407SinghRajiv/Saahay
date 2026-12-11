import React from 'react';
import { AlertTriangle, Users, Anchor, Activity, ShieldAlert, MapPin } from 'lucide-react';
import { useAuthority } from '../../../context/AuthorityContext';

export const AuthorityKPIBar = ({
  talukaCount = 9,
  pendingAlertsCount = 0,
  pendingSOSCount = 0,
  shelters = [],
  teams = [],
  currentTalukaRisk = null
}) => {
  const { isDistrictAuthority, currentAuthority } = useAuthority();

  const totalBeds = shelters.reduce((acc, s) => acc + (s.capacity || s.total_capacity || 0), 0);
  const occupiedBeds = shelters.reduce((acc, s) => acc + (s.occupied_beds || 0), 0);
  const occupancyPercent = totalBeds > 0 ? Math.round((occupiedBeds / totalBeds) * 100) : 0;

  const totalPersonnel = teams.reduce((acc, t) => acc + (t.personnel || 0), 0);
  const totalBoats = teams.reduce((acc, t) => acc + (t.boats || 0), 0);

  return (
    <div className="authority-kpi-bar" style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '0.85rem' }}>
      {/* KPI 1: JURISDICTION SCOPE / LOCAL RISK */}
      {isDistrictAuthority() ? (
        <div className="auth-kpi-card kpi-cyan">
          <div className="kpi-icon-box">
            <Activity color="#0284c7" size={24} />
          </div>
          <div className="kpi-data">
            <span className="kpi-label">Monitored Sectors</span>
            <div className="kpi-val">{talukaCount} Talukas</div>
            <span style={{ fontSize: '0.7rem', color: '#0284c7', fontWeight: '700' }}>
              Consolidated District EOC
            </span>
          </div>
        </div>
      ) : (
        <div className={`auth-kpi-card ${currentTalukaRisk?.risk_level === 'High' ? 'kpi-red' : (currentTalukaRisk?.risk_level === 'Medium' ? 'kpi-amber' : 'kpi-green')}`}>
          <div className="kpi-icon-box">
            <MapPin color={currentTalukaRisk?.risk_level === 'High' ? '#dc2626' : (currentTalukaRisk?.risk_level === 'Medium' ? '#d97706' : '#16a34a')} size={24} />
          </div>
          <div className="kpi-data">
            <span className="kpi-label">Taluka Flood Risk</span>
            <div className="kpi-val" style={{ color: currentTalukaRisk?.risk_level === 'High' ? '#dc2626' : (currentTalukaRisk?.risk_level === 'Medium' ? '#d97706' : '#16a34a') }}>
              {currentTalukaRisk?.risk_level || 'LOW'} ({currentTalukaRisk?.probability !== undefined ? `${currentTalukaRisk.probability}%` : '0%'})
            </div>
            <span style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '700' }}>
              {currentAuthority.talukaId?.toUpperCase()} Taluka Command
            </span>
          </div>
        </div>
      )}

      {/* KPI 2: SOS INCIDENTS */}
      <div className={`auth-kpi-card ${pendingSOSCount > 0 ? 'kpi-red' : 'kpi-green'}`}>
        <div className="kpi-icon-box">
          <ShieldAlert color={pendingSOSCount > 0 ? '#dc2626' : '#10b981'} size={24} />
        </div>
        <div className="kpi-data">
          <span className="kpi-label">{isDistrictAuthority() ? 'District SOS Beacons' : 'Local SOS Beacons'}</span>
          <div className="kpi-val" style={{ color: pendingSOSCount > 0 ? '#dc2626' : '#10b981' }}>
            {pendingSOSCount} Active
          </div>
          <span style={{ fontSize: '0.7rem', color: pendingSOSCount > 0 ? '#b91c1c' : '#15803d', fontWeight: '700' }}>
            {pendingSOSCount > 0 ? 'Immediate Rescue Triage' : 'All Trapped Citizens Safe'}
          </span>
        </div>
      </div>

      {/* KPI 3: AI ALERTS QUEUE */}
      <div className={`auth-kpi-card ${pendingAlertsCount > 0 ? 'kpi-amber' : 'kpi-green'}`}>
        <div className="kpi-icon-box">
          <AlertTriangle color={pendingAlertsCount > 0 ? '#d97706' : '#10b981'} size={24} />
        </div>
        <div className="kpi-data">
          <span className="kpi-label">Pending AI Warnings</span>
          <div className="kpi-val" style={{ color: pendingAlertsCount > 0 ? '#d97706' : '#10b981' }}>
            {pendingAlertsCount} Alerts
          </div>
          <span style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '700' }}>
            Human Approval Gate
          </span>
        </div>
      </div>

      {/* KPI 4: SHELTER BED CAPACITY */}
      <div className="auth-kpi-card kpi-amber">
        <div className="kpi-icon-box">
          <Users color="#d97706" size={24} />
        </div>
        <div className="kpi-data">
          <span className="kpi-label">Safe Shelter Load</span>
          <div className="kpi-val">{occupiedBeds} / {totalBeds}</div>
          <span style={{ fontSize: '0.7rem', color: '#b45309', fontWeight: '700' }}>
            {occupancyPercent}% Occupied ({shelters.length} Shelters)
          </span>
        </div>
      </div>

      {/* KPI 5: RESCUE UNITS */}
      <div className="auth-kpi-card kpi-green">
        <div className="kpi-icon-box">
          <Anchor color="#10b981" size={24} />
        </div>
        <div className="kpi-data">
          <span className="kpi-label">{isDistrictAuthority() ? 'District Forces' : 'Assigned Forces'}</span>
          <div className="kpi-val">{teams.length} Units</div>
          <span style={{ fontSize: '0.7rem', color: '#15803d', fontWeight: '700' }}>
            {totalPersonnel} Responders • {totalBoats} Boats
          </span>
        </div>
      </div>
    </div>
  );
};
