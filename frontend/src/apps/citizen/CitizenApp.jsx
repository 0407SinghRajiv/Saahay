import React, { useState, useEffect, useCallback } from 'react';
import { CitizenNav } from './CitizenNav';
import { CitizenLandingPage } from './components/CitizenLandingPage';
import { AuthModal } from './components/AuthModal';
import { AlertBanner } from '../../components/AlertBanner';
import { WeatherPanel } from '../../components/WeatherPanel';
import { RiskCard } from '../../components/RiskCard';
import { TrendChart } from '../../components/TrendChart';
import { MapView } from '../../components/MapView';
import { RiverTelemetryWidget } from '../../components/RiverTelemetryWidget';
import { Footer } from '../../components/Footer';

import { LostAndFoundNearby } from './components/LostAndFoundNearby';
import { CitizenSimulation } from './components/CitizenSimulation';
import { SafeZoneList } from './components/SafeZoneList';
import { EmergencySOSModal } from './components/EmergencySOSModal';
import { EvacuationGuidanceModal } from './components/EvacuationGuidanceModal';
import { ReportIncidentModal } from './components/ReportIncidentModal';
import { DateSelectionBar, SimulationDisclaimerBanner } from '../../components/DateSelectionBar';
import {
  fetchTalukas,
  fetchWeather,
  predictRisk,
  fetchAllTalukaData,
  fetchActiveAlerts,
  fetchShelters,
  fetchPublicMapIncidents,
  confirmIncidentVote
} from '../../services/api';
import { subscribeToSafeZones } from '../../services/safeZoneService';
import { subscribeToPublicIncidents } from '../../services/incidentService';
import { supabase, signOutCitizen } from '../../services/supabaseClient';
import { useGeolocation } from '../../hooks/useGeolocation';
import { Navigation, ShieldAlert, Waves, Search, ArrowRight, PlusCircle } from 'lucide-react';


export function CitizenApp() {
  const [talukas, setTalukas] = useState([
    { name: 'Ratnagiri', lat: 16.99, long: 73.30 },
    { name: 'Chiplun', lat: 17.53, long: 73.52 },
    { name: 'Khed', lat: 17.72, long: 73.39 },
    { name: 'Sangameshwar', lat: 17.19, long: 73.58 },
    { name: 'Lanja', lat: 16.84, long: 73.55 },
    { name: 'Rajapur', lat: 16.65, long: 73.51 },
    { name: 'Guhagar', lat: 17.48, long: 73.19 },
    { name: 'Dapoli', lat: 17.75, long: 73.18 },
    { name: 'Mandangad', lat: 17.98, long: 73.25 }
  ]);

  const [selectedTaluka, setSelectedTaluka] = useState('Chiplun');
  // Default to landing page for Citizens as requested
  const [activeTab, setActiveTab] = useState('landing'); // 'landing', 'map', 'alerts', 'simulation', 'lostfound'
  const [weatherData, setWeatherData] = useState(null);
  const [riskData, setRiskData] = useState(null);
  const [allTalukaData, setAllTalukaData] = useState({});
  const [activeAlerts, setActiveAlerts] = useState([]);
  const [shelters, setShelters] = useState([]);
  const [publicIncidents, setPublicIncidents] = useState([]);
  const [votedIncidentKeys, setVotedIncidentKeys] = useState({});
  const [isSOSOpen, setIsSOSOpen] = useState(false);
  const [isEvacOpen, setIsEvacOpen] = useState(false);
  const [isReportOpen, setIsReportOpen] = useState(false);
  const [weatherRefreshing, setWeatherRefreshing] = useState(false);

  // Date selection state for simulation mode (defaults strictly to empty string for real-time live data)
  const [selectedDate, setSelectedDate] = useState(() => {
    try {
      // Clear any legacy cross-portal simulation key to protect citizens from stale disaster states
      localStorage.removeItem('sahaay_selected_date');
    } catch {}
    return '';
  });

  // Auth Modal State
  const [isAuthOpen, setIsAuthOpen] = useState(false);
  const [authMode, setAuthMode] = useState('login');
  const [currentUser, setCurrentUser] = useState(() => {
    try {
      const saved = localStorage.getItem('sahaay_citizen_user');
      return saved ? JSON.parse(saved) : null;
    } catch {
      return null;
    }
  });

  // Listen to Supabase Auth State Changes
  useEffect(() => {
    const { data: authListener } = supabase.auth.onAuthStateChange(async (event, session) => {
      if (session?.user) {
        const meta = session.user.user_metadata || {};
        const userObj = {
          id: session.user.id,
          email: session.user.email,
          name: meta.name || 'Ratnagiri Resident',
          phone: meta.phone || '',
          taluka: meta.taluka || 'Chiplun',
          role: meta.role || 'resident',
          shopName: meta.shopName || ''
        };
        setCurrentUser(userObj);
        localStorage.setItem('sahaay_citizen_user', JSON.stringify(userObj));
      } else if (event === 'SIGNED_OUT') {
        setCurrentUser(null);
        localStorage.removeItem('sahaay_citizen_user');
      }
    });

    return () => {
      authListener?.subscription?.unsubscribe();
    };
  }, []);

  // Simulation overlay state for the map
  const [activeSimulation, setActiveSimulation] = useState({
    polygon: null,
    details: null
  });

  const [loading, setLoading] = useState(true);
  const [lastUpdated, setLastUpdated] = useState(null);


  // Independent live weather refresh handler (decoupled from ML prediction)
  const handleRefreshWeather = useCallback(async () => {
    setWeatherRefreshing(true);
    try {
      const freshWeather = await fetchWeather(selectedTaluka, selectedDate, { refresh: true });
      setWeatherData(freshWeather);
      setAllTalukaData((prev) => ({
        ...prev,
        [selectedTaluka]: {
          ...(prev[selectedTaluka] || {}),
          weather: freshWeather
        }
      }));
      if (freshWeather?.fetched_at) {
        const dt = new Date(freshWeather.fetched_at);
        if (!Number.isNaN(dt.getTime())) {
          setLastUpdated(dt);
        }
      }
    } catch (err) {
      console.warn('Manual weather refresh failed; keeping last successful response marked stale:', err);
      setWeatherData((prev) => (prev ? { ...prev, stale: true, weather_status: 'stale' } : prev));
    } finally {
      setWeatherRefreshing(false);
    }
  }, [selectedTaluka, selectedDate]);

  const handleIncidentSubmitted = useCallback(async (submitResponse) => {
    try {
      const refreshed = await fetchPublicMapIncidents();
      const newInc = submitResponse?.incident;
      if (
        newInc &&
        submitResponse?.classification?.public_map_visible &&
        !refreshed.some((item) => item.id === newInc.id)
      ) {
        setPublicIncidents([{ ...newInc, lat: newInc.latitude ?? newInc.lat, long: newInc.longitude ?? newInc.long }, ...refreshed]);
      } else {
        setPublicIncidents(refreshed);
      }
    } catch (err) {
      console.warn('Post-submit map refresh error:', err);
    }
  }, []);
  const loadTalukaData = useCallback(async (talukaName, dateToUse = selectedDate) => {
    try {
      const [wData, rData] = await Promise.all([
        fetchWeather(talukaName, dateToUse),
        predictRisk(talukaName, dateToUse)
      ]);
      setWeatherData(wData);
      setRiskData(rData);
      setLastUpdated(new Date());

      setAllTalukaData((prev) => ({
        ...prev,
        [talukaName]: { weather: wData, risk: rData }
      }));
    } catch (err) {
      console.error(`Error loading data for ${talukaName}:`, err);
    }
  }, [selectedDate]);

  // Date change handler for historical flood presets and calendar selection
  const handleDateChange = useCallback(async (newDate) => {
    setSelectedDate(newDate);
    setLoading(true);
    try {
      const [batch, alerts] = await Promise.all([
        fetchAllTalukaData(talukas, newDate),
        fetchActiveAlerts().catch(() => [])
      ]);
      setAllTalukaData(batch);
      setActiveAlerts(alerts);
      if (batch[selectedTaluka]?.weather && batch[selectedTaluka]?.risk) {
        setWeatherData(batch[selectedTaluka].weather);
        setRiskData(batch[selectedTaluka].risk);
        setLastUpdated(new Date());
      } else {
        await loadTalukaData(selectedTaluka, newDate);
      }
    } catch (err) {
      console.error('Error switching date in citizen portal:', err);
    } finally {
      setLoading(false);
    }
  }, [talukas, selectedTaluka, loadTalukaData]);

  // Note: Cross-portal storage sync intentionally removed to protect live citizens from Authority scenario testing

  const handleNearestFound = useCallback((nearestName) => {
    setSelectedTaluka((prev) => {
      if (prev !== nearestName) {
        if (allTalukaData[nearestName]?.weather && allTalukaData[nearestName]?.risk) {
          setWeatherData(allTalukaData[nearestName].weather);
          setRiskData(allTalukaData[nearestName].risk);
          setLastUpdated(new Date());
        } else {
          loadTalukaData(nearestName);
        }
        return nearestName;
      }
      return prev;
    });
  }, [allTalukaData, loadTalukaData]);

  const {
    isLocating,
    showLocationNote,
    noteText,
    userLocation,
    detectLocation,
    dismissNote
  } = useGeolocation(talukas, handleNearestFound);

  // Initial Data Initialization
  useEffect(() => {
    const initCitizenPortal = async () => {
      try {
        setLoading(true);
        const [talukaList, alertsList, shelterList, incidentsList] = await Promise.all([
          fetchTalukas().catch(() => null),
          fetchActiveAlerts().catch(() => []),
          fetchShelters('', true).catch(() => []),
          fetchPublicMapIncidents().catch(() => [])
        ]);

        const currentTalukas = talukaList && talukaList.length > 0 ? talukaList : talukas;
        if (talukaList && talukaList.length > 0) {
          setTalukas(talukaList);
        }
        setActiveAlerts(alertsList);
        setShelters(shelterList);
        setPublicIncidents(incidentsList);

        const initialBatch = await fetchAllTalukaData(currentTalukas, selectedDate);
        setAllTalukaData(initialBatch);

        const target = 'Chiplun';
        if (initialBatch[target]?.weather && initialBatch[target]?.risk) {
          setWeatherData(initialBatch[target].weather);
          setRiskData(initialBatch[target].risk);
          setLastUpdated(new Date());
        } else {
          await loadTalukaData(target, selectedDate);
        }
      } catch (err) {
        console.error('Citizen portal init error:', err);
      } finally {
        setLoading(false);
      }
    };

    initCitizenPortal();

    // Realtime listener for dynamic safe zones updates from Authority
    const unsubscribeSafeZones = subscribeToSafeZones(async () => {
      try {
        const liveShelters = await fetchShelters('', true);
        setShelters(liveShelters);
      } catch (err) {
        console.error('Realtime safe zone update error:', err);
      }
    });

    // Realtime listener for risk-classified citizen & verified incidents
    const unsubscribeIncidents = subscribeToPublicIncidents(async () => {
      try {
        const liveIncidents = await fetchPublicMapIncidents();
        setPublicIncidents(liveIncidents);
      } catch (err) {
        console.error('Realtime incident map update error:', err);
      }
    });

    return () => {
      if (unsubscribeSafeZones) unsubscribeSafeZones();
      if (unsubscribeIncidents) unsubscribeIncidents();
    };
  }, [loadTalukaData, selectedDate]);

  const handleConfirmIncident = useCallback(async (incidentId, voteType) => {
    const key = `${incidentId}:${voteType}`;
    if (votedIncidentKeys[key]) return;
    const uid = currentUser?.id || 'web-citizen-anon';
    try {
      const res = await confirmIncidentVote(incidentId, uid, voteType);
      setVotedIncidentKeys((prev) => ({ ...prev, [key]: true }));
      if (res?.incident) {
        setPublicIncidents((prev) =>
          prev.map((item) => (item.id === incidentId ? { ...item, ...res.incident } : item))
        );
      } else {
        const refreshed = await fetchPublicMapIncidents();
        setPublicIncidents(refreshed);
      }
    } catch (err) {
      console.warn('Community confirmation feedback note:', err?.message || err);
    }
  }, [votedIncidentKeys, currentUser]);

  const handleSelectTaluka = (name) => {
    setSelectedTaluka(name);
    if (allTalukaData[name]?.weather && allTalukaData[name]?.risk) {
      setWeatherData(allTalukaData[name].weather);
      setRiskData(allTalukaData[name].risk);
      setLastUpdated(new Date());
    } else {
      loadTalukaData(name);
    }
  };

  const handleOpenAuth = (mode = 'login') => {
    setAuthMode(mode);
    setIsAuthOpen(true);
  };

  const handleAuthSuccess = (user) => {
    setCurrentUser(user);
    setActiveTab('map'); // Seamlessly navigate citizen directly to the safety dashboard
  };

  const handleLogout = async () => {
    await signOutCitizen();
    setCurrentUser(null);
  };

  return (
    <div className="app-container" style={{ background: '#f8fafc' }}>
      {/* Top Fixed Citizen Navigation Bar with Home, About Us, News, Login, Sign Up */}
      <CitizenNav
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        talukas={talukas}
        selectedTaluka={selectedTaluka}
        onSelectTaluka={handleSelectTaluka}
        onDetectLocation={detectLocation}
        isLocating={isLocating}
        onOpenSOS={() => setIsSOSOpen(true)}
        currentUser={currentUser}
        onOpenAuth={handleOpenAuth}
        onLogout={handleLogout}
      />

      {/* Persistent High-Visibility Disclaimer when Historical Simulation Mode is Active */}
      {selectedDate && (
        <SimulationDisclaimerBanner
          selectedDate={selectedDate}
          onResetToLive={() => handleDateChange('')}
          portalName="Citizen Safety Portal"
        />
      )}

      {/* Geolocation Notification Toast */}
      {showLocationNote && (
        <div style={{ maxWidth: '1440px', margin: '0.75rem auto 0 auto', padding: '0 1.5rem', width: '100%' }}>
          <div style={{ background: '#eff6ff', border: '1.5px solid #93c5fd', borderRadius: '6px', padding: '0.6rem 1rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <span style={{ fontSize: '0.8rem', color: '#1e40af', fontWeight: '600' }}>
              📍 {noteText}
            </span>
            <button onClick={dismissNote} style={{ background: 'transparent', border: 'none', cursor: 'pointer', color: '#64748b' }}>
              ✕
            </button>
          </div>
        </div>
      )}

      {/* RENDER VIEW 1: LANDING PAGE (DEFAULT FOR CITIZENS) */}
      {activeTab === 'landing' ? (
        <CitizenLandingPage
          onLaunchPortal={(tab = 'map') => setActiveTab(tab)}
          onSelectTaluka={handleSelectTaluka}
          selectedTaluka={selectedTaluka}
          talukas={talukas}
          allTalukaData={allTalukaData}
          onOpenAuth={handleOpenAuth}
          onOpenSOS={() => setIsSOSOpen(true)}
        />
      ) : (
        /* RENDER VIEW 2: INTERACTIVE LIVE SAFETY DASHBOARD */
        <div className="portal-content-wrapper">
          {/* CONSOLIDATED EMERGENCY DIRECTIVE & RISK BANNER */}
          <div style={{ maxWidth: '1440px', margin: '0.75rem auto 0 auto', padding: '0 1.5rem', width: '100%' }}>
            {(() => {
              // Priority 1: Verified official broadcast targeting the selected taluka (or district-wide)
              const currentTalukaAlert = activeAlerts.find(
                (a) =>
                  (a.taluka || '').toLowerCase() === selectedTaluka.toLowerCase() ||
                  (a.taluka || '').toLowerCase() === 'all'
              );

              // Secondary: Alerts for other talukas in the district
              const otherAlerts = activeAlerts.filter(
                (a) => a.id !== currentTalukaAlert?.id && (a.taluka || '').toLowerCase() !== selectedTaluka.toLowerCase()
              );

              const isCriticalAlert = currentTalukaAlert?.severity === 'CRITICAL';
              const isHighRisk = riskData?.risk_level === 'High';
              const isMediumRisk = riskData?.risk_level === 'Medium';
              const nearestCamp = shelters.find(s => (s.taluka || '').toLowerCase() === selectedTaluka.toLowerCase()) || shelters[0];
              const availableBeds = nearestCamp ? Math.max(0, (nearestCamp.total_capacity || 0) - (nearestCamp.occupied_beds || 0)) : 0;

              return (
                <div style={{ display: 'flex', flexDirection: 'column', gap: '0.65rem' }}>
                  {/* Case A: Verified Official Broadcast Active for Current Taluka */}
                  {currentTalukaAlert ? (
                    <div
                      style={{
                        background: isCriticalAlert ? '#fef2f2' : '#fffbeb',
                        borderLeft: `5px solid ${isCriticalAlert ? '#dc2626' : '#d97706'}`,
                        border: `1px solid ${isCriticalAlert ? '#fca5a5' : '#fcd34d'}`,
                        borderLeftWidth: '5px',
                        padding: '1rem 1.25rem',
                        borderRadius: '8px',
                        boxShadow: '0 2px 8px rgba(0,0,0,0.04)'
                      }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: '0.75rem' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', flexWrap: 'wrap' }}>
                          <ShieldAlert color={isCriticalAlert ? '#dc2626' : '#d97706'} size={22} />
                          <div>
                            <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
                              <strong style={{ fontSize: '0.95rem', color: isCriticalAlert ? '#991b1b' : '#92400e' }}>
                                {currentTalukaAlert.title} — {selectedTaluka.toUpperCase()}
                              </strong>
                              <span style={{ fontSize: '0.68rem', fontWeight: '800', background: isCriticalAlert ? '#fee2e2' : '#fef3c7', color: isCriticalAlert ? '#991b1b' : '#92400e', padding: '0.15rem 0.45rem', borderRadius: '4px' }}>
                                VERIFIED OFFICIAL BROADCAST
                              </span>
                            </div>
                            {currentTalukaAlert.created_at && (
                              <span style={{ fontSize: '0.72rem', color: '#64748b' }}>
                                Issued: {new Date(currentTalukaAlert.created_at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                              </span>
                            )}
                          </div>
                        </div>

                        <button
                          onClick={() => setIsEvacOpen(true)}
                          style={{
                            background: isCriticalAlert ? '#dc2626' : '#d97706',
                            color: '#ffffff',
                            border: 'none',
                            padding: '0.5rem 1rem',
                            borderRadius: '6px',
                            fontWeight: '700',
                            fontSize: '0.8rem',
                            cursor: 'pointer',
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: '0.35rem',
                            boxShadow: '0 2px 4px rgba(0,0,0,0.15)'
                          }}
                        >
                          <Navigation size={14} /> View Evacuation Guidance
                        </button>
                      </div>

                      <p style={{ fontSize: '0.85rem', color: '#334155', marginTop: '0.5rem', lineHeight: '1.5', margin: '0.5rem 0 0 0' }}>
                        {currentTalukaAlert.message}
                      </p>

                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '1rem', marginTop: '0.6rem', fontSize: '0.78rem', color: '#475569', paddingTop: '0.5rem', borderTop: '1px solid rgba(0,0,0,0.06)' }}>
                        {currentTalukaAlert.shelter_destination && (
                          <span>
                            🏠 <strong>Safe Zone:</strong> {currentTalukaAlert.shelter_destination}
                          </span>
                        )}
                        {currentTalukaAlert.helpline && (
                          <span>
                            📞 <strong>Emergency Helpline:</strong> <a href={`tel:${currentTalukaAlert.helpline}`} style={{ color: '#0284c7', textDecoration: 'none', fontWeight: '700' }}>{currentTalukaAlert.helpline}</a>
                          </span>
                        )}
                      </div>
                    </div>
                  ) : isHighRisk ? (
                    /* Case B: High Automated Risk Level (No Manual Alert Overriding) */
                    <div
                      style={{
                        background: 'linear-gradient(90deg, #991b1b 0%, #dc2626 100%)',
                        borderRadius: '8px',
                        padding: '1rem 1.25rem',
                        color: '#ffffff',
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'center',
                        flexWrap: 'wrap',
                        gap: '0.75rem',
                        boxShadow: '0 4px 12px rgba(220,38,38,0.2)'
                      }}
                    >
                      <div style={{ display: 'flex', alignItems: 'center', gap: '0.75rem' }}>
                        <ShieldAlert size={26} color="#fef08a" />
                        <div>
                          <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
                            <h4 style={{ margin: 0, fontSize: '0.95rem', fontWeight: '800', letterSpacing: '0.3px' }}>
                              CRITICAL FLOOD ALERT — {selectedTaluka.toUpperCase()}
                            </h4>
                            <span style={{ fontSize: '0.68rem', fontWeight: '800', background: 'rgba(255,255,255,0.2)', padding: '0.15rem 0.45rem', borderRadius: '4px' }}>
                              {riskData?.probability ?? 75}% RISK PROBABILITY
                            </span>
                          </div>
                          <p style={{ margin: '0.2rem 0 0 0', fontSize: '0.8rem', color: '#fecaca' }}>
                            {nearestCamp ? (
                              <>Nearest Safe Shelter: <strong>{nearestCamp.name}</strong> ({availableBeds > 0 ? `${availableBeds} beds available` : 'Open'})</>
                            ) : (
                              'High river surge anticipated. Prepare for potential relocation.'
                            )}
                          </p>
                        </div>
                      </div>

                      <button
                        onClick={() => setIsEvacOpen(true)}
                        style={{
                          background: '#ffffff',
                          color: '#991b1b',
                          border: 'none',
                          padding: '0.55rem 1.1rem',
                          borderRadius: '6px',
                          fontWeight: '800',
                          fontSize: '0.82rem',
                          cursor: 'pointer',
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: '0.4rem',
                          boxShadow: '0 2px 6px rgba(0,0,0,0.2)'
                        }}
                      >
                        <Navigation size={15} /> Get Evacuation Guidance
                      </button>
                    </div>
                  ) : isMediumRisk ? (
                    /* Case C: Medium Automated Risk Level (No Manual Alert Overriding) */
                    <AlertBanner
                      riskLevel="Medium"
                      talukaName={selectedTaluka}
                      selectedTaluka={selectedTaluka}
                      probability={riskData?.probability ?? 50}
                      lastUpdated={lastUpdated}
                      loading={loading}
                    />
                  ) : null}

                  {/* Compact District Notice for Other Active Alerts */}
                  {otherAlerts.length > 0 && (
                    <div
                      style={{
                        background: '#f8fafc',
                        border: '1px solid #cbd5e1',
                        borderRadius: '6px',
                        padding: '0.45rem 0.85rem',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'space-between',
                        flexWrap: 'wrap',
                        gap: '0.5rem',
                        fontSize: '0.78rem',
                        color: '#475569'
                      }}
                    >
                      <span>
                        ⚠️ <strong>Other Active Alerts in District:</strong>{' '}
                        {otherAlerts.map((oa, idx) => (
                          <button
                            key={oa.id}
                            onClick={() => handleSelectTaluka(oa.taluka)}
                            style={{
                              background: 'transparent',
                              border: 'none',
                              color: oa.severity === 'CRITICAL' ? '#dc2626' : '#d97706',
                              fontWeight: '700',
                              cursor: 'pointer',
                              padding: '0 0.25rem',
                              textDecoration: 'underline'
                            }}
                          >
                            {oa.taluka} ({oa.severity}){idx < otherAlerts.length - 1 ? ',' : ''}
                          </button>
                        ))}
                      </span>
                      <span style={{ fontSize: '0.72rem', color: '#94a3b8' }}>
                        Click a taluka to view local status
                      </span>
                    </div>
                  )}
                </div>
              );
            })()}
          </div>

          <main className="main-content" style={{ paddingTop: '0.5rem' }}>
            {/* TAB 1: LIVE MAP & SAFE ZONES */}
            {activeTab === 'map' && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: '1.5rem' }}>
                <div className="dashboard-grid">
                  <div className="dashboard-left">
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.6rem', flexWrap: 'wrap', gap: '0.5rem' }}>
                      <span style={{ fontSize: '0.82rem', fontWeight: '700', color: '#475569' }}>
                        Live Citizen Hazard Map & Shelter Overview
                      </span>
                      <button
                        type="button"
                        onClick={() => setIsReportOpen(true)}
                        style={{
                          display: 'inline-flex',
                          alignItems: 'center',
                          gap: '0.4rem',
                          background: '#dc2626',
                          color: '#ffffff',
                          border: 'none',
                          borderRadius: '6px',
                          padding: '0.45rem 0.9rem',
                          fontSize: '0.8rem',
                          fontWeight: '800',
                          cursor: 'pointer',
                          boxShadow: '0 2px 6px rgba(220, 38, 38, 0.25)'
                        }}
                      >
                        <PlusCircle size={15} />
                        <span>Report Flood / Hazard</span>
                      </button>
                    </div>
                    <MapView
                      talukas={talukas}
                      selectedTaluka={selectedTaluka}
                      allTalukaData={allTalukaData}
                      userLocation={userLocation}
                      onSelectTaluka={handleSelectTaluka}
                      shelters={shelters}
                      incidents={publicIncidents}
                      onConfirmIncident={handleConfirmIncident}
                      simulationPolygon={activeSimulation.polygon}
                      simulationDetails={activeSimulation.details}
                      mode="citizen"
                    />

                    {/* Interactive 72-Hour Precipitation & Hourly Forecast Timeline */}
                    <TrendChart
                      selectedTaluka={selectedTaluka}
                      currentRainfall={weatherData?.current?.rainfall_24h || 0}
                      forecastData={weatherData?.forecast_72h || weatherData?.hourly_forecast}
                      loading={loading}
                    />
                  </div>


                  <div className="dashboard-right">
                    <RiskCard
                      riskData={riskData}
                      weatherData={weatherData}
                      talukaName={selectedTaluka}
                      selectedTaluka={selectedTaluka}
                      loading={loading}
                      onRefresh={() => loadTalukaData(selectedTaluka)}
                    />

                    {/* ECMWF GloFAS Live River Water Level & Flood Telemetry Widget */}
                    <RiverTelemetryWidget
                      taluka={selectedTaluka}
                      lat={talukas.find(t => t.name.toLowerCase() === selectedTaluka.toLowerCase())?.lat || 17.53}
                      lon={talukas.find(t => t.name.toLowerCase() === selectedTaluka.toLowerCase())?.long || 73.52}
                      selectedDate={selectedDate}
                    />

                    <WeatherPanel
                      weatherData={weatherData}
                      selectedTaluka={selectedTaluka}
                      loading={loading}
                      refreshing={weatherRefreshing}
                      onRefreshWeather={handleRefreshWeather}
                    />
                  </div>
                </div>

                {/* Designated Safe Shelters (Full Width Multi-Column) */}
                <SafeZoneList
                  shelters={shelters}
                  currentTaluka={selectedTaluka}
                  onOpenEvacuationRoute={() => setIsEvacOpen(true)}
                />

                {/* Quick Access to Specialized Citizen Tools */}
                <div
                  style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))',
                    gap: '1rem',
                    marginTop: '0.5rem'
                  }}
                >
                  <div
                    onClick={() => setActiveTab('simulation')}
                    style={{
                      background: '#ffffff',
                      border: '1px solid #e2e8f0',
                      borderRadius: '10px',
                      padding: '1.25rem',
                      display: 'flex',
                      flexDirection: 'column',
                      justifyContent: 'space-between',
                      gap: '0.75rem',
                      cursor: 'pointer',
                      boxShadow: '0 2px 6px rgba(0,0,0,0.03)'
                    }}
                  >
                    <div style={{ display: 'flex', alignItems: 'flex-start', gap: '0.75rem' }}>
                      <div style={{ background: '#e0f2fe', color: '#0284c7', padding: '0.6rem', borderRadius: '8px', display: 'flex' }}>
                        <Waves size={22} />
                      </div>
                      <div>
                        <h4 style={{ margin: 0, fontSize: '0.95rem', fontWeight: '700', color: '#0f172a' }}>
                          Flood Progression Simulation
                        </h4>
                        <p style={{ margin: '0.25rem 0 0 0', fontSize: '0.78rem', color: '#64748b', lineHeight: '1.4' }}>
                          Simulate water spread, inundation contours, and historical deluge scenarios for {selectedTaluka}.
                        </p>
                      </div>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', color: '#0284c7', fontSize: '0.8rem', fontWeight: '700' }}>
                      <span>Open Simulation Sandbox</span>
                      <ArrowRight size={14} />
                    </div>
                  </div>

                  <div
                    onClick={() => setActiveTab('lostfound')}
                    style={{
                      background: '#ffffff',
                      border: '1px solid #e2e8f0',
                      borderRadius: '10px',
                      padding: '1.25rem',
                      display: 'flex',
                      flexDirection: 'column',
                      justifyContent: 'space-between',
                      gap: '0.75rem',
                      cursor: 'pointer',
                      boxShadow: '0 2px 6px rgba(0,0,0,0.03)'
                    }}
                  >
                    <div style={{ display: 'flex', alignItems: 'flex-start', gap: '0.75rem' }}>
                      <div style={{ background: '#fef3c7', color: '#d97706', padding: '0.6rem', borderRadius: '8px', display: 'flex' }}>
                        <Search size={22} />
                      </div>
                      <div>
                        <h4 style={{ margin: 0, fontSize: '0.95rem', fontWeight: '700', color: '#0f172a' }}>
                          Community Lost & Found
                        </h4>
                        <p style={{ margin: '0.25rem 0 0 0', fontSize: '0.78rem', color: '#64748b', lineHeight: '1.4' }}>
                          Report missing family members or lost belongings, or search found reports in your taluka.
                        </p>
                      </div>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', color: '#d97706', fontSize: '0.8rem', fontWeight: '700' }}>
                      <span>Access Lost & Found Network</span>
                      <ArrowRight size={14} />
                    </div>
                  </div>
                </div>
              </div>
            )}

            {/* TAB 2: ALERTS & GUIDANCE */}
            {activeTab === 'alerts' && (
              <div>
                <div className="dashboard-grid">
                  <div className="dashboard-left">
                    <div style={{ background: '#ffffff', border: '2px solid #0f172a', borderRadius: '8px', padding: '1.5rem', boxShadow: '4px 4px 0px rgba(15,23,42,0.1)' }}>
                      <h2 style={{ fontFamily: 'var(--font-heading)', fontSize: '1.3rem', fontWeight: '800', color: '#0f172a', marginBottom: '1rem' }}>
                        🚨 Active Advisory & Emergency Action Steps
                      </h2>

                      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '1rem' }}>
                        <div style={{ background: '#f0fdf4', border: '1.5px solid #86efac', borderRadius: '8px', padding: '1rem' }}>
                          <h4 style={{ color: '#166534', fontWeight: '800', marginBottom: '0.5rem' }}>✅ What You SHOULD Do:</h4>
                          <ul style={{ fontSize: '0.82rem', color: '#14532d', paddingLeft: '1.2rem', lineHeight: '1.6' }}>
                            <li>Move family & pets to designated elevated relief centers or upper floors.</li>
                            <li>Keep battery torch, mobile power bank, and IDs in a waterproof ziplock.</li>
                            <li>Unplug major electrical equipment from sockets.</li>
                            <li>Check on elderly neighbors and community members.</li>
                          </ul>
                        </div>

                        <div style={{ background: '#fef2f2', border: '1.5px solid #fca5a5', borderRadius: '8px', padding: '1rem' }}>
                          <h4 style={{ color: '#991b1b', fontWeight: '800', marginBottom: '0.5rem' }}>❌ What You MUST AVOID:</h4>
                          <ul style={{ fontSize: '0.82rem', color: '#7f1d1d', paddingLeft: '1.2rem', lineHeight: '1.6' }}>
                            <li>Do not walk, swim, or drive through flooded river roads or culverts.</li>
                            <li>Do not touch fallen electric wires or poles.</li>
                            <li>Do not spread unverified rumors on social media.</li>
                            <li>Do not stay in dilapidated structures near river embankments.</li>
                          </ul>
                        </div>
                      </div>
                    </div>

                    <div style={{ marginTop: '1.5rem' }}>
                      <TrendChart
                        selectedTaluka={selectedTaluka}
                        currentRainfall={weatherData?.current?.rainfall_24h || 0}
                        forecastData={weatherData?.forecast_72h || weatherData?.hourly_forecast}
                        loading={loading}
                      />
                    </div>
                  </div>

                  <div className="dashboard-right">
                    <RiskCard
                      riskData={riskData}
                      weatherData={weatherData}
                      talukaName={selectedTaluka}
                      selectedTaluka={selectedTaluka}
                      loading={loading}
                      onRefresh={() => loadTalukaData(selectedTaluka)}
                    />
                  </div>
                </div>
              </div>
            )}

            {/* TAB 3: FLOOD PROGRESSION SIMULATION */}
            {activeTab === 'simulation' && (
              <div>
                {/* Historical Deluge Scenario Selector (Scoped to Simulation View) */}
                <div style={{ marginBottom: '1.25rem' }}>
                  <DateSelectionBar
                    selectedDate={selectedDate}
                    onDateChange={handleDateChange}
                    loading={loading}
                    portalName="Citizen Simulation Sandbox"
                    isSimulationView={true}
                  />
                </div>

                <CitizenSimulation
                  currentTaluka={selectedTaluka}
                  onSimulationChange={setActiveSimulation}
                />
                <div style={{ marginTop: '1.5rem' }}>
                  <MapView
                    talukas={talukas}
                    selectedTaluka={selectedTaluka}
                    allTalukaData={allTalukaData}
                    userLocation={userLocation}
                    onSelectTaluka={handleSelectTaluka}
                    shelters={shelters}
                    incidents={publicIncidents}
                    onConfirmIncident={handleConfirmIncident}
                    simulationPolygon={activeSimulation.polygon}
                    simulationDetails={activeSimulation.details}
                    mode="citizen"
                    title={`FLOOD SPREAD VISUALIZER — ${selectedTaluka.toUpperCase()}`}
                  />
                </div>
              </div>
            )}

            {/* TAB 4: NEARBY LOST & FOUND */}
            {activeTab === 'lostfound' && (
              <div>
                <LostAndFoundNearby
                  currentTaluka={selectedTaluka}
                  userLocation={userLocation}
                  currentUser={currentUser}
                  onOpenAuth={() => {
                    setAuthMode('login');
                    setIsAuthOpen(true);
                  }}
                />

              </div>
            )}
          </main>
        </div>
      )}

      {/* Auth Modal for Citizen & Shopkeeper Login / Signup */}
      <AuthModal
        isOpen={isAuthOpen}
        onClose={() => setIsAuthOpen(false)}
        initialMode={authMode}
        onAuthSuccess={handleAuthSuccess}
      />

      {/* Emergency Helpline & Live SOS Modal */}
      <EmergencySOSModal
        isOpen={isSOSOpen}
        onClose={() => setIsSOSOpen(false)}
        currentUser={currentUser}
        defaultTaluka={selectedTaluka}
        userLocation={userLocation}
      />

      {/* Citizen Incident Reporting Modal (Backend-Driven Classification, No Manual Toggles) */}
      <ReportIncidentModal
        isOpen={isReportOpen}
        onClose={() => setIsReportOpen(false)}
        talukas={talukas}
        defaultTaluka={selectedTaluka}
        userLocation={userLocation}
        currentUser={currentUser}
        onIncidentSubmitted={handleIncidentSubmitted}
      />

      {/* Evacuation Route & Shelter Guidance Modal */}
      <EvacuationGuidanceModal
        isOpen={isEvacOpen}
        onClose={() => setIsEvacOpen(false)}
        selectedTaluka={selectedTaluka}
        shelters={shelters}
        userLocation={userLocation}
        activeBroadcast={activeAlerts.find(a => a.taluka?.toLowerCase() === selectedTaluka.toLowerCase())}
      />

      <Footer lastUpdated={lastUpdated} />
    </div>
  );
}
