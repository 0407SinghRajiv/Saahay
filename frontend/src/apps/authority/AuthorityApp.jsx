import React, { useState, useEffect, useCallback } from 'react';
import { AuthorityProvider, useAuthority } from '../../context/AuthorityContext';
import { AuthorityLogin } from './components/AuthorityLogin';
import { AuthorityNav } from './AuthorityNav';
import { AuthorityKPIBar } from './components/AuthorityKPIBar';
import { AlertApprovalQueue } from './components/AlertApprovalQueue';
import { SafePlaceManager } from './components/SafePlaceManager';
import { ResourceAllocation } from './components/ResourceAllocation';
import { AuthoritySOSQueue } from './components/AuthoritySOSQueue';
import { AuthorityLostFound } from './components/AuthorityLostFound';
import { DamagePhotoAudit } from './components/DamagePhotoAudit';
import { AuthoritySimulationEngine } from './components/AuthoritySimulationEngine';
import { ModelAnalytics } from './components/ModelAnalytics';
import { CitizenDirectory } from './components/CitizenDirectory';
import { AuthorityRiverTelemetry } from './components/AuthorityRiverTelemetry';
import { RiverTelemetryWidget } from '../../components/RiverTelemetryWidget';
import { MapView } from '../../components/MapView';
import { DateSelectionBar, SimulationDisclaimerBanner } from '../../components/DateSelectionBar';
import { AlertOctagon } from 'lucide-react';

import {
  fetchTalukas,
  fetchAllTalukaData,
  fetchAllAlerts,
  fetchShelters,
  createSafePlace,
  updateSafePlace,
  deleteSafePlace,
  updateShelterOccupancy,
  fetchResourceTeams,
  assignResourceTeam,
  fetchSOSAlerts,
  updateSOSStatus,
  fetchLostFound,
  updateLostFoundStatus,
  fetchDamagePhotos
} from '../../services/api';
import { subscribeToSafeZones } from '../../services/safeZoneService';
import { subscribeToPublicIncidents } from '../../services/incidentService';
import { TALUKAS_CONFIG } from '../../services/mockData';

function AuthorityDashboardInner() {
  const { currentAuthority, isAuthenticated, isDistrictAuthority, isTalukaAuthority, canAccessTaluka } = useAuthority();

  const [talukas, setTalukas] = useState(TALUKAS_CONFIG);
  const [selectedTaluka, setSelectedTaluka] = useState('Chiplun');
  const [activeTab, setActiveTab] = useState('map'); // 'map', 'alerts', 'safeplaces', 'resources', 'sos', 'lostfound', 'damage', 'simulation', 'analytics', 'citizens'
  const [allTalukaData, setAllTalukaData] = useState({});
  const [alerts, setAlerts] = useState([]);
  const [shelters, setShelters] = useState([]);
  const [teams, setTeams] = useState([]);
  const [sosList, setSOSList] = useState([]);
  const [lostFoundList, setLostFoundList] = useState([]);
  const [incidentReports, setIncidentReports] = useState([]);
  const [loading, setLoading] = useState(true);

  // Date selection state for Authority tactical simulation & scenario modeling
  const [selectedDate, setSelectedDate] = useState(() => {
    try {
      return localStorage.getItem('sahaay_authority_sim_date') || '';
    } catch {
      return '';
    }
  });

  // Simulation polygon overlay state for Tactical Map
  const [activeSimulation, setActiveSimulation] = useState({
    polygon: null,
    details: null
  });

  // Sync selected taluka when switching between District and Taluka Authority
  useEffect(() => {
    if (isTalukaAuthority() && currentAuthority?.talukaId) {
      const matched = talukas.find(t => (t.id || t.name.toLowerCase()) === currentAuthority.talukaId.toLowerCase());
      setSelectedTaluka(matched ? matched.name : currentAuthority.talukaId.toUpperCase());
    }
  }, [currentAuthority, isTalukaAuthority, talukas]);

  const loadData = useCallback(async (dateToUse = selectedDate) => {
    try {
      const [talukaList, alertsList, shelterList, teamList, sosData, lfData, incData] = await Promise.all([
        fetchTalukas().catch(() => TALUKAS_CONFIG),
        fetchAllAlerts().catch(() => []),
        fetchShelters().catch(() => []),
        fetchResourceTeams().catch(() => []),
        fetchSOSAlerts().catch(() => []),
        fetchLostFound().catch(() => []),
        fetchDamagePhotos().catch(() => [])
      ]);

      if (talukaList && talukaList.length > 0) setTalukas(talukaList);
      setAlerts(alertsList);
      setShelters(shelterList);
      setTeams(teamList);
      setSOSList(sosData);
      setLostFoundList(lfData);
      setIncidentReports(incData);

      const batchData = await fetchAllTalukaData(talukaList || talukas, dateToUse);
      setAllTalukaData(batchData);

      // Re-fetch alerts to pick up any AI draft alerts triggered by high risk
      const updatedAlerts = await fetchAllAlerts().catch(() => alertsList);
      setAlerts(updatedAlerts);
    } catch (err) {
      console.error('Authority load error:', err);
    } finally {
      setLoading(false);
    }
  }, [talukas, selectedDate]);

  const handleDateChange = (newDate) => {
    setSelectedDate(newDate);
    try {
      if (newDate) {
        localStorage.setItem('sahaay_authority_sim_date', newDate);
      } else {
        localStorage.removeItem('sahaay_authority_sim_date');
      }
    } catch {}
    setLoading(true);
    loadData(newDate);
  };

  // Synchronize Authority simulation date across tabs within Authority portal
  useEffect(() => {
    const handleStorage = (e) => {
      if (e.key === 'sahaay_authority_sim_date') {
        const newD = e.newValue || '';
        if (newD !== selectedDate) {
          setSelectedDate(newD);
          loadData(newD);
        }
      }
    };
    window.addEventListener('storage', handleStorage);
    return () => window.removeEventListener('storage', handleStorage);
  }, [selectedDate, loadData]);

    useEffect(() => {
    loadData();
    const unsubscribe = subscribeToSafeZones(() => {
      loadData();
    });
    const unsubscribeIncidents = subscribeToPublicIncidents(() => {
      loadData();
    });
    return () => {
      if (unsubscribe) unsubscribe();
      if (unsubscribeIncidents) unsubscribeIncidents();
    };
  }, [loadData]);

  // If not authenticated, display official Authority Login screen
  if (!isAuthenticated || !currentAuthority) {
    return <AuthorityLogin />;
  }

  // JURISDICTION FILTERING
  const visibleTalukas = isDistrictAuthority()
    ? talukas
    : talukas.filter(t => (t.id || t.name.toLowerCase()) === (currentAuthority.talukaId || '').toLowerCase());

  const visibleAlerts = isDistrictAuthority()
    ? alerts
    : alerts.filter(a => canAccessTaluka(a.talukaId || a.taluka));

  const visibleShelters = isDistrictAuthority()
    ? shelters
    : shelters.filter(s => canAccessTaluka(s.talukaId || s.taluka));

  const visibleTeams = isDistrictAuthority()
    ? teams
    : teams.filter(t => canAccessTaluka(t.talukaId || t.current_taluka));

  const visibleSOS = isDistrictAuthority()
    ? sosList
    : sosList.filter(s => canAccessTaluka(s.talukaId || s.taluka));

  const visibleLostFound = isDistrictAuthority()
    ? lostFoundList
    : lostFoundList.filter(item => canAccessTaluka(item.talukaId || item.taluka));

  const visibleIncidents = isDistrictAuthority()
    ? incidentReports
    : incidentReports.filter(item => canAccessTaluka(item.talukaId || item.taluka));

  const criticalUnverifiedCount = visibleIncidents.filter(i => i.status === 'community_reported').length;
  const staleIncidentsCount = visibleIncidents.filter(i => i.is_stale).length;

  const pendingAlertsCount = visibleAlerts.filter(a => a.status === 'pending_review').length;
  const pendingSOSCount = visibleSOS.filter(s => s.status === 'PENDING').length;

  const currentTalukaData = allTalukaData[selectedTaluka] || {};

  // Handlers for Safe Places CRUD
  const handleCreateSafePlace = async (data) => {
    await createSafePlace(data);
    await loadData();
  };

  const handleUpdateSafePlace = async (id, data) => {
    await updateSafePlace(id, data);
    await loadData();
  };

  const handleDeleteSafePlace = async (id) => {
    await deleteSafePlace(id);
    await loadData();
  };

  const handleUpdateOccupancy = async (id, delta) => {
    await updateShelterOccupancy(id, delta);
    await loadData();
  };

  // Handlers for SOS
  const handleUpdateSOS = async (sosId, updateData) => {
    await updateSOSStatus(sosId, updateData);
    await loadData();
  };

  // Handlers for Lost & Found
  const handleUpdateLostFound = async (id, status, remarks, updatedBy) => {
    await updateLostFoundStatus(id, status, remarks, updatedBy);
    await loadData();
  };

  return (
    <div className="authority-app-root">
      {/* Tactical Top Nav Bar */}
      <AuthorityNav
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        pendingAlertCount={pendingAlertsCount}
        pendingSOSCount={pendingSOSCount}
      />

      {/* Persistent Top-Level Disclaimer when Simulation Mode is Active */}
      {selectedDate && (
        <SimulationDisclaimerBanner
          selectedDate={selectedDate}
          onResetToLive={() => handleDateChange('')}
          portalName="Authority Command Center"
          isAuthority={true}
        />
      )}

      {/* Historical Simulation & Live Date Selector Bar */}
      <DateSelectionBar
        selectedDate={selectedDate}
        onDateChange={handleDateChange}
        loading={loading}
        portalName="Authority Command Center"
        storageKey="sahaay_authority_sim_date"
      />

      <div className="authority-content">
        {/* KPI Strip */}
        <AuthorityKPIBar
          talukaCount={visibleTalukas.length}
          pendingAlertsCount={pendingAlertsCount}
          pendingSOSCount={pendingSOSCount}
          shelters={visibleShelters}
          teams={visibleTeams}
          currentTalukaRisk={currentTalukaData.risk}
        />

        {/* TAB 1: TACTICAL MAP & OVERVIEW */}
        {activeTab === 'map' && (
          <div>
            <div style={{ display: 'grid', gridTemplateColumns: '2fr 1fr', gap: '1.25rem' }}>
              <div>
                <MapView
                  talukas={visibleTalukas}
                  selectedTaluka={selectedTaluka}
                  allTalukaData={allTalukaData}
                  onSelectTaluka={setSelectedTaluka}
                  shelters={visibleShelters}
                  resourceTeams={visibleTeams}
                  incidents={visibleIncidents}
                  simulationPolygon={activeSimulation.polygon}
                  simulationDetails={activeSimulation.details}
                  mode="authority"
                  title={isDistrictAuthority() ? "TACTICAL GIS RISK MAP // RATNAGIRI DISTRICT EOC" : `TACTICAL GIS RISK MAP // ${selectedTaluka.toUpperCase()} TALUKA`}
                  subtitle={isDistrictAuthority() ? "// RATNAGIRI DISTRICT CONSOLIDATED SATELLITE OVERLAY" : `// ${selectedTaluka.toUpperCase()} TALUKA INCIDENT COMMAND OVERLAY`}
                />
              </div>

              {/* Side Telemetry Panel for selected taluka */}
              <div style={{ background: '#ffffff', border: '2px solid #0f172a', borderRadius: '8px', padding: '1.25rem', display: 'flex', flexDirection: 'column', gap: '1rem', boxShadow: '4px 4px 0px rgba(15,23,42,0.1)' }}>
                <div style={{ borderBottom: '1.5px solid #e2e8f0', paddingBottom: '0.75rem' }}>
                  <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', color: '#0284c7', textTransform: 'uppercase', fontWeight: '700' }}>
                    Sector Telemetry Inspector
                  </span>
                  <h3 style={{ fontSize: '1.3rem', fontWeight: '800', color: '#0f172a', marginTop: '0.2rem' }}>
                    {selectedTaluka.toUpperCase()} TALUKA
                  </h3>
                  <span style={{ fontSize: '0.72rem', color: '#64748b' }}>
                    Jurisdiction: <strong>{isDistrictAuthority() ? 'District Access' : 'Local Command'}</strong>
                  </span>
                </div>

                <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', padding: '0.85rem', borderRadius: '6px' }}>
                  <div style={{ fontSize: '0.72rem', color: '#64748b', fontWeight: '700' }}>PREDICTED RISK STATUS:</div>
                  <div style={{ fontSize: '1.35rem', fontWeight: '800', color: currentTalukaData.risk?.risk_level === 'High' ? '#dc2626' : (currentTalukaData.risk?.risk_level === 'Medium' ? '#d97706' : '#16a34a'), marginTop: '0.2rem' }}>
                    {currentTalukaData.risk?.risk_level || 'LOW'} ({currentTalukaData.risk?.probability !== undefined ? `${currentTalukaData.risk.probability}%` : '0%'})
                  </div>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.6rem' }}>
                  <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', padding: '0.75rem', borderRadius: '6px' }}>
                    <div style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700' }}>24H RAIN</div>
                    <div style={{ fontSize: '1.1rem', fontWeight: '800', color: '#0f172a' }}>
                      {currentTalukaData.weather?.current?.rainfall_24h ?? 0} mm
                    </div>
                  </div>
                  <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', padding: '0.75rem', borderRadius: '6px' }}>
                    <div style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700' }}>HUMIDITY</div>
                    <div style={{ fontSize: '1.1rem', fontWeight: '800', color: '#0f172a' }}>
                      {currentTalukaData.weather?.current?.humidity ?? 85}%
                    </div>
                  </div>
                </div>

                {/* Sector Selector (Only District Authority can choose any of 9 Talukas) */}
                {isDistrictAuthority() ? (
                  <div>
                    <label style={{ fontSize: '0.75rem', color: '#334155', fontWeight: '700', display: 'block', marginBottom: '0.3rem' }}>
                      Focus Sector (District View):
                    </label>
                    <select
                      value={selectedTaluka}
                      onChange={(e) => setSelectedTaluka(e.target.value)}
                      style={{ width: '100%', background: '#ffffff', border: '1.5px solid #0f172a', color: '#0f172a', padding: '0.5rem', borderRadius: '6px', fontSize: '0.82rem', fontWeight: '700' }}
                    >
                      {talukas.map((t) => (
                        <option key={t.id || t.name} value={t.name}>
                          {t.name} Taluka
                        </option>
                      ))}
                    </select>
                  </div>
                ) : (
                  <div style={{ background: '#f0f9ff', padding: '0.6rem', borderRadius: '6px', border: '1px solid #bae6fd', fontSize: '0.75rem', color: '#0369a1' }}>
                    🔒 <strong>Jurisdiction Locked:</strong> {selectedTaluka} Taluka Command
                  </div>
                )}

                <div style={{ marginTop: 'auto', paddingTop: '0.75rem', borderTop: '1px solid #e2e8f0', display: 'flex', flexDirection: 'column', gap: '0.4rem' }}>
                  <button
                    onClick={() => setActiveTab('alerts')}
                    style={{ width: '100%', background: '#dc2626', color: '#ffffff', border: 'none', borderRadius: '6px', padding: '0.6rem', fontWeight: '800', fontSize: '0.8rem', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.4rem' }}
                  >
                    REVIEW PENDING ALERTS ({pendingAlertsCount})
                  </button>
                  <button
                    onClick={() => setActiveTab('sos')}
                    style={{ width: '100%', background: '#b91c1c', color: '#ffffff', border: 'none', borderRadius: '6px', padding: '0.55rem', fontWeight: '800', fontSize: '0.78rem', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.4rem' }}
                  >
                    EMERGENCY SOS QUEUE ({pendingSOSCount})
                  </button>
                </div>
              </div>
            </div>

            {/* Live River Flow Telemetry for Current Sector / Jurisdiction */}
            <div style={{ marginTop: '1.25rem' }}>
              <RiverTelemetryWidget
                taluka={selectedTaluka}
                lat={talukas.find(t => t.name.toLowerCase() === selectedTaluka.toLowerCase())?.lat || 17.53}
                lon={talukas.find(t => t.name.toLowerCase() === selectedTaluka.toLowerCase())?.long || 73.52}
                isAuthority={true}
                authorityName={currentAuthority.name || 'Incident Commander'}
                onAlertBroadcasted={loadData}
                selectedDate={selectedDate}
              />
            </div>

            {/* High-Priority Pending Review Alert Banner (Replaces full duplicate panel) */}
            {pendingAlertsCount > 0 ? (
              <div
                style={{
                  marginTop: '1.25rem',
                  background: '#fef2f2',
                  border: '1.5px solid #fecaca',
                  borderLeft: '5px solid #dc2626',
                  padding: '1rem 1.25rem',
                  borderRadius: '8px',
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  flexWrap: 'wrap',
                  gap: '0.75rem',
                  boxShadow: '0 2px 8px rgba(220,38,38,0.08)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '0.75rem' }}>
                  <AlertOctagon size={24} color="#dc2626" />
                  <div>
                    <strong style={{ fontSize: '0.95rem', color: '#991b1b' }}>
                      {pendingAlertsCount} AI Early Warning Alert{pendingAlertsCount > 1 ? 's' : ''} Awaiting Officer Review
                    </strong>
                    <p style={{ margin: '0.2rem 0 0 0', fontSize: '0.78rem', color: '#475569' }}>
                      Automated ML flood inundation forecasts are quarantined. Explicit officer authorization is required to broadcast.
                    </p>
                  </div>
                </div>
                <button
                  onClick={() => setActiveTab('alerts')}
                  style={{
                    background: '#dc2626',
                    color: '#ffffff',
                    border: 'none',
                    padding: '0.5rem 1rem',
                    borderRadius: '6px',
                    fontWeight: '800',
                    fontSize: '0.8rem',
                    cursor: 'pointer',
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: '0.35rem',
                    boxShadow: '0 2px 4px rgba(220,38,38,0.2)'
                  }}
                >
                  Review In Approval Queue ({pendingAlertsCount}) →
                </button>
              </div>
            ) : null}

            {/* Live Unverified Critical Community Incidents Notification Banner */}
            {(criticalUnverifiedCount > 0 || staleIncidentsCount > 0) && (
              <div
                style={{
                  marginTop: '1rem',
                  background: '#fff7ed',
                  border: '1.5px solid #fdba74',
                  borderLeft: '5px solid #ea580c',
                  padding: '0.9rem 1.25rem',
                  borderRadius: '8px',
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  flexWrap: 'wrap',
                  gap: '0.75rem'
                }}
              >
                <div>
                  <strong style={{ fontSize: '0.92rem', color: '#9a3412' }}>
                    {criticalUnverifiedCount} Critical Community Incident{criticalUnverifiedCount === 1 ? '' : 's'} Live on Citizen Map
                    {staleIncidentsCount > 0 ? ` • ${staleIncidentsCount} Flagged Stale` : ''}
                  </strong>
                  <p style={{ margin: '0.2rem 0 0 0', fontSize: '0.78rem', color: '#7c2d12' }}>
                    Shown publicly as Unverified Community Reports. Verify, escalate into official warnings, reject, or revalidate evidence.
                  </p>
                </div>
                <button
                  onClick={() => setActiveTab('damage')}
                  style={{
                    background: '#ea580c',
                    color: '#ffffff',
                    border: 'none',
                    padding: '0.5rem 1rem',
                    borderRadius: '6px',
                    fontWeight: '800',
                    fontSize: '0.8rem',
                    cursor: 'pointer'
                  }}
                >
                  Open Incident Audit & Verification →
                </button>
              </div>
            )}
          </div>
        )}

        {/* TAB: RIVER TELEMETRY & 7-DAY HYDROGRAPH COMMAND */}
        {activeTab === 'river' && (
          <AuthorityRiverTelemetry
            talukas={visibleTalukas}
            selectedTaluka={selectedTaluka}
            onSelectTaluka={setSelectedTaluka}
            onAlertBroadcasted={loadData}
            selectedDate={selectedDate}
          />
        )}

        {/* TAB 2: ALERTS & EARLY WARNING GATEWAY */}
        {activeTab === 'alerts' && (
          <AlertApprovalQueue
            alerts={visibleAlerts}
            talukas={visibleTalukas}
            onRefreshAlerts={loadData}
          />
        )}

        {/* TAB 3: SAFE PLACES (FULL CRUD) */}
        {activeTab === 'safeplaces' && (
          <SafePlaceManager
            shelters={visibleShelters}
            talukas={visibleTalukas}
            selectedTaluka={selectedTaluka}
            onCreateSafePlace={handleCreateSafePlace}
            onUpdateSafePlace={handleUpdateSafePlace}
            onUpdateOccupancy={handleUpdateOccupancy}
            onDeleteSafePlace={handleDeleteSafePlace}
          />
        )}

        {/* TAB 4: RESOURCES & FORCE MOBILIZATION */}
        {activeTab === 'resources' && (
          <ResourceAllocation
            shelters={visibleShelters}
            teams={visibleTeams}
            talukas={visibleTalukas}
            onRefreshData={loadData}
          />
        )}

        {/* TAB 5: CITIZEN SOS INCIDENT QUEUE */}
        {activeTab === 'sos' && (
          <AuthoritySOSQueue
            sosList={visibleSOS}
            teams={visibleTeams}
            onUpdateSOS={handleUpdateSOS}
            onAssignTeam={assignResourceTeam}
            onNavigateToMap={(talukaName) => {
              if (talukaName) setSelectedTaluka(talukaName);
              setActiveTab('map');
            }}
          />
        )}

        {/* TAB 6: COMMUNITY LOST & FOUND RECONNECT */}
        {activeTab === 'lostfound' && (
          <AuthorityLostFound
            items={visibleLostFound}
            onUpdateStatus={handleUpdateLostFound}
            onRefresh={loadData}
          />
        )}


        {/* TAB 7: DAMAGE PHOTO AUDIT */}
        {activeTab === 'damage' && (
          <DamagePhotoAudit talukas={visibleTalukas} />
        )}

        {/* TAB 8: WHAT-IF HYDRO SIMULATION */}
        {activeTab === 'simulation' && (
          <AuthoritySimulationEngine
            selectedTaluka={selectedTaluka}
            talukas={visibleTalukas}
            onSimulationChange={setActiveSimulation}
          />
        )}

        {/* TAB 9: AI MODEL ANALYTICS */}
        {activeTab === 'analytics' && (
          <ModelAnalytics talukas={visibleTalukas} selectedTaluka={selectedTaluka} />
        )}

        {/* TAB 10: CITIZEN DIRECTORY */}
        {activeTab === 'citizens' && (
          <CitizenDirectory talukas={visibleTalukas} />
        )}
      </div>
    </div>
  );
}

export function AuthorityApp() {
  return (
    <AuthorityProvider>
      <AuthorityDashboardInner />
    </AuthorityProvider>
  );
}
