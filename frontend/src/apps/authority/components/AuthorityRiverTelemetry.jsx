import React, { useState, useEffect } from 'react';
import {
  Waves,
  RefreshCw,
  Search,
  Calendar
} from 'lucide-react';
import { useAuthority } from '../../../context/AuthorityContext';
import { RiverTelemetryWidget } from '../../../components/RiverTelemetryWidget';
import { fetchAllRiverTelemetry } from '../../../services/api';

export const AuthorityRiverTelemetry = ({
  talukas = [],
  selectedTaluka = 'Chiplun',
  onSelectTaluka = () => {},
  onAlertBroadcasted = () => {},
  selectedDate: propDate = null
}) => {
  const { currentAuthority, isDistrictAuthority, isTalukaAuthority, canAccessTaluka } = useAuthority();

  const [allTelemetry, setAllTelemetry] = useState(null);
  const [refreshing, setRefreshing] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL'); // 'ALL', 'DANGER', 'WARNING', 'NORMAL'

  // Synchronized Selected Date (respects propDate or Authority simulation key)
  const [effectiveDate, setEffectiveDate] = useState(() => (propDate !== undefined && propDate !== null ? propDate : (localStorage.getItem('sahaay_authority_sim_date') || '')));

  useEffect(() => {
    if (propDate !== undefined && propDate !== null) {
      setEffectiveDate(propDate || '');
    }
  }, [propDate]);

  useEffect(() => {
    const handleStorage = (e) => {
      if (e.key === 'sahaay_authority_sim_date') {
        setEffectiveDate(e.newValue || '');
      }
    };
    window.addEventListener('storage', handleStorage);
    return () => window.removeEventListener('storage', handleStorage);
  }, []);

  // Default active taluka to the authority's jurisdiction or selectedTaluka
  const initialTaluka = isTalukaAuthority() && currentAuthority?.talukaId
    ? talukas.find(t => (t.id || t.name.toLowerCase()) === currentAuthority.talukaId.toLowerCase())?.name || selectedTaluka
    : selectedTaluka;

  const [activeTaluka, setActiveTaluka] = useState(initialTaluka);

  // Sync if selectedTaluka changes from parent
  useEffect(() => {
    if (selectedTaluka && (!isTalukaAuthority() || canAccessTaluka(selectedTaluka))) {
      setActiveTaluka(selectedTaluka);
    }
  }, [selectedTaluka, isTalukaAuthority, canAccessTaluka]);

  // Load all telemetry
  const loadTelemetry = async (dateParam = effectiveDate) => {
    try {
      const data = await fetchAllRiverTelemetry(dateParam);
      if (data && data.basins) {
        setAllTelemetry(data);
      }
    } catch (err) {
      console.error('Failed to load district river telemetry:', err);
    } finally {
      setRefreshing(false);
    }
  };

  useEffect(() => {
    loadTelemetry(effectiveDate);
  }, [effectiveDate]);

  const handleRefresh = () => {
    setRefreshing(true);
    loadTelemetry(effectiveDate);
  };

  const handleBasinClick = (talukaName) => {
    if (isDistrictAuthority() || canAccessTaluka(talukaName)) {
      setActiveTaluka(talukaName);
      onSelectTaluka(talukaName);
    }
  };

  // Convert basins dict or array to list
  const basinsList = allTelemetry?.basins
    ? Object.values(allTelemetry.basins)
    : talukas.map(t => ({
        taluka: t.name,
        taluka_id: t.name.toLowerCase(),
        river: `${t.name} River Basin`,
        lat: t.lat,
        lon: t.long,
        current_peak_discharge: 12.4,
        warning_threshold: 45.0,
        danger_threshold: 100.0,
        current_status: 'NORMAL'
      }));

  // Filter based on jurisdiction
  const visibleBasins = isDistrictAuthority()
    ? basinsList
    : basinsList.filter(b => canAccessTaluka(b.taluka_id || b.taluka));

  // Search & Status filter
  const filteredBasins = visibleBasins.filter(b => {
    const matchesSearch =
      (b.taluka || '').toLowerCase().includes(searchQuery.toLowerCase()) ||
      (b.river || b.river_basin || '').toLowerCase().includes(searchQuery.toLowerCase());
    
    if (!matchesSearch) return false;
    if (statusFilter === 'ALL') return true;
    return (b.current_status || 'NORMAL') === statusFilter;
  });

  const dangerCount = visibleBasins.filter(b => b.current_status === 'DANGER').length;
  const warningCount = visibleBasins.filter(b => b.current_status === 'WARNING').length;
  const normalCount = visibleBasins.filter(b => (b.current_status || 'NORMAL') === 'NORMAL').length;

  const currentTalukaObj = talukas.find(
    t => t.name.toLowerCase() === activeTaluka.toLowerCase()
  ) || { name: activeTaluka, lat: 17.53, long: 73.52 };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '1.25rem' }}>
      {/* Top Banner & Telemetry KPIs */}
      <div style={{
        background: '#ffffff',
        border: '2px solid #0f172a',
        borderRadius: '10px',
        padding: '1.25rem 1.5rem',
        boxShadow: '4px 4px 0px rgba(15,23,42,0.08)'
      }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '1rem' }}>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
              <div style={{
                background: '#e0f2fe',
                padding: '0.5rem',
                borderRadius: '8px',
                color: '#0284c7',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center'
              }}>
                <Waves size={24} />
              </div>
              <div>
                <span style={{ fontSize: '0.7rem', fontFamily: 'var(--font-mono)', color: '#0284c7', textTransform: 'uppercase', fontWeight: '800' }}>
                  ECMWF GloFAS • Real-Time Hydrological Radar
                </span>
                <h2 style={{ fontSize: '1.4rem', fontWeight: '900', color: '#0f172a', margin: '0.1rem 0 0 0' }}>
                  {isDistrictAuthority()
                    ? 'DISTRICT RIVER TELEMETRY & STREAMFLOW COMMAND'
                    : `${activeTaluka.toUpperCase()} RIVER FLOW & DISCHARGE TELEMETRY`}
                </h2>
              </div>
            </div>
            <p style={{ margin: '0.4rem 0 0 0', fontSize: '0.8rem', color: '#64748b' }}>
              {isDistrictAuthority()
                ? 'Continuous hydrological telemetry across all 9 Ratnagiri river basins with calibrated discharge meters & predictive 7-day hydrographs.'
                : `Dedicated streamflow monitoring for ${activeTaluka} Taluka river basin under local Tehsildar jurisdiction.`}
            </p>
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', flexWrap: 'wrap' }}>
            {effectiveDate && (
              <span style={{
                background: '#fee2e2',
                border: '1.5px solid #dc2626',
                color: '#991b1b',
                padding: '0.45rem 0.8rem',
                borderRadius: '6px',
                fontSize: '0.78rem',
                fontWeight: '900',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.35rem'
              }}>
                <Calendar size={14} />
                <span>DELUGE DATE: {effectiveDate}</span>
              </span>
            )}
            <button
              onClick={handleRefresh}
              disabled={refreshing}
              style={{
                background: '#f8fafc',
                border: '1.5px solid #cbd5e1',
                padding: '0.5rem 0.85rem',
                borderRadius: '6px',
                fontSize: '0.8rem',
                fontWeight: '700',
                color: '#334155',
                cursor: 'pointer',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.4rem'
              }}
            >
              <RefreshCw size={14} className={refreshing ? 'spin' : ''} />
              <span>Refresh Telemetry</span>
            </button>
          </div>
        </div>

        {/* Quick KPI Strip */}
        <div style={{
          marginTop: '1.25rem',
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))',
          gap: '0.75rem',
          paddingTop: '1rem',
          borderTop: '1px solid #e2e8f0'
        }}>
          <div style={{ background: '#f8fafc', border: '1px solid #e2e8f0', padding: '0.75rem 1rem', borderRadius: '8px' }}>
            <div style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700', textTransform: 'uppercase' }}>
              Monitored Basins
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: '900', color: '#0f172a', marginTop: '0.1rem' }}>
              {visibleBasins.length} {visibleBasins.length === 1 ? 'Taluka' : 'Talukas'}
            </div>
            <div style={{ fontSize: '0.7rem', color: '#0284c7', fontWeight: '600' }}>
              {isDistrictAuthority() ? 'All 9 River Catchments' : 'Assigned Jurisdiction'}
            </div>
          </div>

          <div style={{ background: dangerCount > 0 ? '#fef2f2' : '#f8fafc', border: `1px solid ${dangerCount > 0 ? '#fca5a5' : '#e2e8f0'}`, padding: '0.75rem 1rem', borderRadius: '8px' }}>
            <div style={{ fontSize: '0.68rem', color: dangerCount > 0 ? '#dc2626' : '#64748b', fontWeight: '700', textTransform: 'uppercase' }}>
              Danger Mark Exceeded
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: '900', color: dangerCount > 0 ? '#dc2626' : '#0f172a', marginTop: '0.1rem' }}>
              {dangerCount} Basins
            </div>
            <div style={{ fontSize: '0.7rem', color: dangerCount > 0 ? '#b91c1c' : '#16a34a', fontWeight: '700' }}>
              {dangerCount > 0 ? 'Immediate Broadcast Recommended' : 'No Critical Overflows'}
            </div>
          </div>

          <div style={{ background: warningCount > 0 ? '#fffbeb' : '#f8fafc', border: `1px solid ${warningCount > 0 ? '#fde68a' : '#e2e8f0'}`, padding: '0.75rem 1rem', borderRadius: '8px' }}>
            <div style={{ fontSize: '0.68rem', color: warningCount > 0 ? '#d97706' : '#64748b', fontWeight: '700', textTransform: 'uppercase' }}>
              Warning Surge Active
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: '900', color: warningCount > 0 ? '#d97706' : '#0f172a', marginTop: '0.1rem' }}>
              {warningCount} Basins
            </div>
            <div style={{ fontSize: '0.7rem', color: warningCount > 0 ? '#b45309' : '#64748b', fontWeight: '600' }}>
              {warningCount > 0 ? 'Water Level Rising Rapidly' : 'Stable Water Levels'}
            </div>
          </div>

          <div style={{ background: '#f0fdf4', border: '1px solid #bbf7d0', padding: '0.75rem 1rem', borderRadius: '8px' }}>
            <div style={{ fontSize: '0.68rem', color: '#16a34a', fontWeight: '700', textTransform: 'uppercase' }}>
              Normal Flow Rate
            </div>
            <div style={{ fontSize: '1.4rem', fontWeight: '900', color: '#16a34a', marginTop: '0.1rem' }}>
              {normalCount} Basins
            </div>
            <div style={{ fontSize: '0.7rem', color: '#15803d', fontWeight: '600' }}>
              Below Warning Marks
            </div>
          </div>
        </div>
      </div>

      {/* Main Grid: Sector Telemetry Widget (Full Deep-Dive) + District Basin Matrix */}
      <div style={{
        display: 'grid',
        gridTemplateColumns: isDistrictAuthority() ? '1.4fr 1fr' : '1fr',
        gap: '1.25rem',
        alignItems: 'start'
      }}>
        {/* LEFT / PRIMARY: High-Detail River Telemetry & 7-Day Hydrograph Forecast */}
        <div style={{ display: 'flex', flexDirection: 'column', gap: '1rem' }}>
          {/* Active Taluka Selector (for District Authority) */}
          {isDistrictAuthority() && (
            <div style={{
              background: '#ffffff',
              border: '1.5px solid #cbd5e1',
              borderRadius: '8px',
              padding: '0.75rem 1rem',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              flexWrap: 'wrap',
              gap: '0.5rem'
            }}>
              <span style={{ fontSize: '0.8rem', fontWeight: '800', color: '#334155' }}>
                Active Sector Focus:
              </span>
              <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
                {talukas.map((t) => (
                  <button
                    key={t.name}
                    onClick={() => handleBasinClick(t.name)}
                    style={{
                      background: activeTaluka.toLowerCase() === t.name.toLowerCase() ? '#0f172a' : '#f1f5f9',
                      color: activeTaluka.toLowerCase() === t.name.toLowerCase() ? '#ffffff' : '#334155',
                      border: 'none',
                      borderRadius: '6px',
                      padding: '0.35rem 0.7rem',
                      fontSize: '0.75rem',
                      fontWeight: '700',
                      cursor: 'pointer',
                      transition: 'all 0.15s ease'
                    }}
                  >
                    {t.name}
                  </button>
                ))}
              </div>
            </div>
          )}

          {/* Embedded River Telemetry Widget (Includes 7-Day Forecast, Meters, and Authority Broadcast Console) */}
          <RiverTelemetryWidget
            taluka={activeTaluka}
            lat={currentTalukaObj.lat}
            lon={currentTalukaObj.long}
            isAuthority={true}
            authorityName={currentAuthority?.name || 'Emergency Operations Cell'}
            onAlertBroadcasted={onAlertBroadcasted}
            selectedDate={effectiveDate}
          />
        </div>

        {/* RIGHT (For District View): 9-Taluka Basin Grid & Quick Selector */}
        {isDistrictAuthority() && (
          <div style={{
            background: '#ffffff',
            border: '2px solid #0f172a',
            borderRadius: '10px',
            padding: '1.25rem',
            boxShadow: '4px 4px 0px rgba(15,23,42,0.08)',
            display: 'flex',
            flexDirection: 'column',
            gap: '0.85rem'
          }}>
            <div style={{ borderBottom: '1.5px solid #e2e8f0', paddingBottom: '0.65rem' }}>
              <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', color: '#0284c7', textTransform: 'uppercase', fontWeight: '800' }}>
                District-Wide River Roster
              </span>
              <h3 style={{ fontSize: '1.15rem', fontWeight: '900', color: '#0f172a', margin: '0.15rem 0 0 0' }}>
                All 9 River Basins
              </h3>
            </div>

            {/* Filter & Search Bar */}
            <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
              <div style={{ position: 'relative', flex: 1, minWidth: '130px' }}>
                <Search size={14} style={{ position: 'absolute', left: '8px', top: '50%', transform: 'translateY(-50%)', color: '#94a3b8' }} />
                <input
                  type="text"
                  placeholder="Search basin..."
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  style={{
                    width: '100%',
                    padding: '0.4rem 0.5rem 0.4rem 1.8rem',
                    borderRadius: '6px',
                    border: '1.5px solid #cbd5e1',
                    fontSize: '0.78rem',
                    color: '#0f172a'
                  }}
                />
              </div>

              <select
                value={statusFilter}
                onChange={(e) => setStatusFilter(e.target.value)}
                style={{
                  padding: '0.4rem 0.6rem',
                  borderRadius: '6px',
                  border: '1.5px solid #cbd5e1',
                  fontSize: '0.75rem',
                  fontWeight: '700',
                  color: '#334155',
                  background: '#f8fafc'
                }}
              >
                <option value="ALL">All Statuses</option>
                <option value="DANGER">🔴 Danger Only</option>
                <option value="WARNING">🟡 Warning Only</option>
                <option value="NORMAL">🟢 Normal Only</option>
              </select>
            </div>

            {/* Basin Cards List */}
            <div style={{
              display: 'flex',
              flexDirection: 'column',
              gap: '0.6rem',
              maxHeight: '560px',
              overflowY: 'auto',
              paddingRight: '0.2rem'
            }}>
              {filteredBasins.map((basin) => {
                const isCurrent = (basin.taluka || '').toLowerCase() === activeTaluka.toLowerCase();
                const status = basin.current_status || 'NORMAL';
                const isDanger = status === 'DANGER';
                const isWarn = status === 'WARNING';
                const discharge = basin.current_peak_discharge || 0;
                const warnThresh = basin.warning_threshold || basin.warning_threshold_m3s || 45;
                const dangerThresh = basin.danger_threshold || basin.danger_threshold_m3s || 100;
                const progressPct = Math.min(100, Math.max(5, (discharge / dangerThresh) * 100));

                return (
                  <div
                    key={basin.taluka || basin.taluka_id}
                    onClick={() => handleBasinClick(basin.taluka)}
                    style={{
                      background: isCurrent ? '#f0f9ff' : '#ffffff',
                      border: isCurrent
                        ? '2px solid #0284c7'
                        : `1.5px solid ${isDanger ? '#fca5a5' : isWarn ? '#fde68a' : '#e2e8f0'}`,
                      borderRadius: '8px',
                      padding: '0.75rem 0.9rem',
                      cursor: 'pointer',
                      transition: 'all 0.15s ease',
                      boxShadow: isCurrent ? '0 2px 8px rgba(2, 132, 199, 0.15)' : 'none'
                    }}
                  >
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                      <div>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                          <span style={{ fontSize: '0.88rem', fontWeight: '900', color: '#0f172a' }}>
                            {basin.taluka}
                          </span>
                          {isCurrent && (
                            <span style={{ fontSize: '0.62rem', background: '#0284c7', color: '#ffffff', padding: '0.1rem 0.35rem', borderRadius: '4px', fontWeight: '800' }}>
                              SELECTED
                            </span>
                          )}
                        </div>
                        <span style={{ fontSize: '0.72rem', color: '#64748b' }}>
                          {basin.river || basin.river_basin || `${basin.taluka} Basin`}
                        </span>
                      </div>

                      <span style={{
                        fontSize: '0.7rem',
                        fontWeight: '800',
                        padding: '0.2rem 0.5rem',
                        borderRadius: '12px',
                        background: isDanger ? '#fee2e2' : isWarn ? '#fef3c7' : '#dcfce7',
                        color: isDanger ? '#dc2626' : isWarn ? '#d97706' : '#16a34a',
                        border: `1px solid ${isDanger ? '#fca5a5' : isWarn ? '#fde68a' : '#bbf7d0'}`
                      }}>
                        {isDanger ? '🔴 DANGER' : isWarn ? '🟡 WARNING' : '🟢 NORMAL'}
                      </span>
                    </div>

                    {/* Flow numbers and progress bar */}
                    <div style={{ marginTop: '0.5rem' }}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem' }}>
                        <span style={{ color: '#475569', fontWeight: '600' }}>
                          Discharge: <strong style={{ color: isDanger ? '#dc2626' : isWarn ? '#d97706' : '#0f172a' }}>{discharge} m³/s</strong>
                        </span>
                        <span style={{ color: '#94a3b8', fontSize: '0.68rem' }}>
                          Warn: {warnThresh} | Danger: {dangerThresh}
                        </span>
                      </div>

                      <div style={{
                        marginTop: '0.3rem',
                        height: '6px',
                        background: '#e2e8f0',
                        borderRadius: '6px',
                        overflow: 'hidden'
                      }}>
                        <div style={{
                          height: '100%',
                          width: `${progressPct}%`,
                          background: isDanger ? '#ef4444' : isWarn ? '#f59e0b' : '#38bdf8',
                          borderRadius: '6px',
                          transition: 'width 0.4s ease'
                        }} />
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
