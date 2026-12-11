import React, { useState } from 'react';
import { PhoneCall, AlertCircle, ShieldAlert, HeartPulse, Truck, PhoneForwarded, X, Radio, Send, CheckCircle2, MapPin, Users } from 'lucide-react';
import { createSOSAlert } from '../../../services/api';
import { TALUKAS_CONFIG } from '../../../services/mockData';

export const EmergencySOSModal = ({ isOpen, onClose, currentUser = null, defaultTaluka = 'Chiplun', userLocation = null }) => {
  const [activeView, setActiveView] = useState('sos_form'); // 'sos_form' | 'helplines'
  const [formData, setFormData] = useState({
    name: currentUser?.name || '',
    phone: currentUser?.phone || '',
    talukaId: defaultTaluka.toLowerCase(),
    talukaName: defaultTaluka,
    landmark: '',
    victimCount: 1,
    waterLevel: 'KNEE_HIGH',
    needsMedical: false,
    needsRescueBoat: true,
    hasElderlyOrInfants: false,
    notes: ''
  });
  const [gpsState, setGpsState] = useState({
    acquiring: false,
    coords: userLocation ? { lat: userLocation.lat, long: userLocation.long } : null,
    error: null
  });
  const [submitting, setSubmitting] = useState(false);
  const [submittedBeacon, setSubmittedBeacon] = useState(null);
  const [error, setError] = useState(null);

  if (!isOpen) return null;

  const handleAcquireGPS = () => {
    if (!navigator.geolocation) {
      setGpsState(prev => ({ ...prev, error: 'GPS not supported by your browser. Please enter landmark.' }));
      return;
    }
    setGpsState(prev => ({ ...prev, acquiring: true, error: null }));
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setGpsState({
          acquiring: false,
          coords: { lat: pos.coords.latitude, long: pos.coords.longitude },
          error: null
        });
      },
      (err) => {
        console.warn('GPS acquisition error:', err);
        setGpsState(prev => ({
          ...prev,
          acquiring: false,
          error: 'Could not detect GPS. Please provide your landmark and street below.'
        }));
      },
      { enableHighAccuracy: true, timeout: 8000 }
    );
  };

  const helplines = [
    {
      title: 'NDRF National Helpline',
      desc: 'National Disaster Response Force Headquarters & Rapid Deployment',
      number: '1078',
      tel: '1078',
      icon: <ShieldAlert color="#dc2626" size={24} />,
      badge: '24/7 TOLL FREE'
    },
    {
      title: 'State Disaster Management (Maharashtra)',
      desc: 'SDRF Emergency Operations Center Mantralaya',
      number: '1070',
      tel: '1070',
      icon: <PhoneForwarded color="#0284c7" size={24} />,
      badge: 'STATE EOC'
    },
    {
      title: 'Ratnagiri District Disaster Control Room',
      desc: 'District Collectorate Flood Operations Room',
      number: '02352-222233',
      tel: '02352222233',
      icon: <PhoneCall color="#059669" size={24} />,
      badge: 'DISTRICT HQ'
    },
    {
      title: 'Chiplun Flood Cell Helpline',
      desc: 'Dedicated Chiplun Vashishti River Flood Control Desk',
      number: '02355-252028',
      tel: '02355252028',
      icon: <AlertCircle color="#d97706" size={24} />,
      badge: 'CHIPLUN LOCAL'
    },
    {
      title: 'Emergency Ambulance Service',
      desc: 'Immediate medical transport and first aid',
      number: '108',
      tel: '108',
      icon: <HeartPulse color="#dc2626" size={24} />,
      badge: 'MEDICAL'
    },
    {
      title: 'Police & Public Safety',
      desc: 'All-India unified emergency response',
      number: '112',
      tel: '112',
      icon: <Truck color="#2563eb" size={24} />,
      badge: 'POLICE'
    }
  ];

  const handleSubmitSOS = async (e) => {
    e.preventDefault();
    if (!formData.phone || formData.phone.length < 5) {
      setError('Please provide a reachable contact telephone number.');
      return;
    }
    if (!formData.landmark) {
      setError('Please provide your location landmark or building name.');
      return;
    }

    try {
      setSubmitting(true);
      setError(null);

      const lat = gpsState.coords?.lat || userLocation?.lat || TALUKAS_CONFIG[formData.talukaId]?.lat || 17.53;
      const long = gpsState.coords?.long || userLocation?.long || TALUKAS_CONFIG[formData.talukaId]?.long || 73.52;

      const payload = {
        talukaId: formData.talukaId,
        talukaName: TALUKAS_CONFIG[formData.talukaId]?.name || formData.talukaName,
        citizenName: formData.name || 'Anonymous Citizen',
        phone: formData.phone,
        location: {
          landmark: formData.landmark,
          lat,
          long
        },
        victimCount: Number(formData.victimCount) || 1,
        waterLevel: formData.waterLevel,
        specialNeeds: [
          formData.needsMedical ? 'Emergency First Aid / Medical' : null,
          formData.needsRescueBoat ? 'Inflatable Boat / Lifejackets' : null,
          formData.hasElderlyOrInfants ? 'Elderly / Infant in care' : null
        ].filter(Boolean),
        notes: formData.notes,
        severity: formData.waterLevel === 'ROOFTOP_STRANDED' || formData.waterLevel === 'FIRST_FLOOR_SUBMERGED' ? 'CRITICAL' : 'HIGH'
      };

      const result = await createSOSAlert(payload);
      setSubmittedBeacon(result);
    } catch (err) {
      console.error('Error submitting SOS:', err);
      setError('Failed to transmit emergency beacon. Please call emergency helplines immediately!');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="modal-overlay" onClick={onClose} style={{ zIndex: 9999 }}>
      <div 
        className="modal-content-card" 
        onClick={(e) => e.stopPropagation()}
        style={{ maxWidth: '640px', width: '92%', maxHeight: '90vh', overflowY: 'auto', border: '3px solid #dc2626' }}
      >
        <div className="modal-header" style={{ borderBottom: '2px solid #fee2e2', paddingBottom: '0.75rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
            <div style={{ background: '#fee2e2', padding: '0.5rem', borderRadius: '50%', animation: 'pulse 1.5s infinite' }}>
              <Radio color="#dc2626" size={24} />
            </div>
            <div>
              <h2 style={{ fontFamily: 'var(--font-heading)', fontSize: '1.25rem', fontWeight: '900', color: '#991b1b', letterSpacing: '0.5px' }}>
                EMERGENCY RESCUE & SOS BEACON
              </h2>
              <p style={{ fontSize: '0.78rem', color: '#64748b' }}>
                Transmit live GPS & distress coordinates directly to Taluka & District Disaster Control Room.
              </p>
            </div>
          </div>
          <button className="modal-close-btn" onClick={onClose}>
            <X size={20} />
          </button>
        </div>

        {/* Permanent Quick-Dial Strip */}
        <div style={{ marginTop: '0.75rem', background: '#fef2f2', border: '1.5px solid #fecaca', borderRadius: '8px', padding: '0.65rem 0.85rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: '0.35rem', flexWrap: 'wrap', gap: '0.3rem' }}>
            <span style={{ fontSize: '0.74rem', fontWeight: '800', color: '#991b1b', display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
              <PhoneCall size={14} /> Immediate danger? Call emergency responders directly:
            </span>
            <span style={{ fontSize: '0.65rem', fontWeight: '800', color: '#991b1b', background: '#fee2e2', padding: '0.1rem 0.35rem', borderRadius: '4px' }}>
              24/7 TOLL-FREE
            </span>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(130px, 1fr))', gap: '0.4rem' }}>
            <a href="tel:112" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.35rem', background: '#dc2626', color: '#fff', padding: '0.45rem 0.5rem', borderRadius: '6px', fontSize: '0.78rem', fontWeight: '800', textDecoration: 'none' }}>
              <PhoneCall size={13} /> 112 (Police)
            </a>
            <a href="tel:1078" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.35rem', background: '#b91c1c', color: '#fff', padding: '0.45rem 0.5rem', borderRadius: '6px', fontSize: '0.78rem', fontWeight: '800', textDecoration: 'none' }}>
              <ShieldAlert size={13} /> 1078 (NDRF)
            </a>
            <a href="tel:02352222233" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.35rem', background: '#0f172a', color: '#fff', padding: '0.45rem 0.5rem', borderRadius: '6px', fontSize: '0.78rem', fontWeight: '800', textDecoration: 'none' }}>
              <Radio size={13} /> 02352-222233 (EOC)
            </a>
          </div>
        </div>

        {/* View Switcher Tabs */}
        <div style={{ display: 'flex', gap: '0.5rem', marginTop: '0.75rem', background: '#f1f5f9', padding: '0.25rem', borderRadius: '6px' }}>
          <button
            type="button"
            onClick={() => setActiveView('sos_form')}
            style={{
              flex: 1,
              padding: '0.55rem',
              border: 'none',
              borderRadius: '4px',
              fontWeight: '800',
              fontSize: '0.82rem',
              cursor: 'pointer',
              background: activeView === 'sos_form' ? '#dc2626' : 'transparent',
              color: activeView === 'sos_form' ? '#ffffff' : '#475569',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '0.4rem'
            }}
          >
            <Radio size={16} /> Transmit SOS Beacon
          </button>
          <button
            type="button"
            onClick={() => setActiveView('helplines')}
            style={{
              flex: 1,
              padding: '0.55rem',
              border: 'none',
              borderRadius: '4px',
              fontWeight: '800',
              fontSize: '0.82rem',
              cursor: 'pointer',
              background: activeView === 'helplines' ? '#0f172a' : 'transparent',
              color: activeView === 'helplines' ? '#ffffff' : '#475569',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '0.4rem'
            }}
          >
            <PhoneCall size={16} /> All Emergency Helplines
          </button>
        </div>

        {activeView === 'sos_form' ? (
          submittedBeacon ? (
            <div style={{ padding: '1.5rem 1rem', textAlign: 'center' }}>
              <div style={{ width: '56px', height: '56px', borderRadius: '50%', background: '#dcfce7', display: 'flex', alignItems: 'center', justifyContent: 'center', margin: '0 auto 0.75rem auto' }}>
                <CheckCircle2 size={32} color="#16a34a" />
              </div>
              <h3 style={{ fontSize: '1.2rem', fontWeight: '900', color: '#166534', marginBottom: '0.35rem' }}>
                DISTRESS BEACON LOGGED IN DISPATCH QUEUE
              </h3>
              <p style={{ fontSize: '0.8rem', color: '#15803d', marginBottom: '1rem' }}>
                Your emergency beacon has been securely transmitted to the disaster control room.
              </p>

              <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1rem', maxWidth: '440px', margin: '0 auto', textAlign: 'left', fontSize: '0.85rem' }}>
                <p style={{ marginBottom: '0.35rem' }}><strong>Queue Ticket:</strong> <span style={{ color: '#dc2626', fontWeight: '800', fontFamily: 'monospace' }}>{submittedBeacon.id}</span></p>
                <p style={{ marginBottom: '0.35rem' }}><strong>Target EOC:</strong> {submittedBeacon.talukaName} Disaster Control Room</p>
                <p style={{ marginBottom: '0.35rem' }}><strong>Queue Status:</strong> <span style={{ background: '#fee2e2', color: '#991b1b', padding: '0.15rem 0.45rem', borderRadius: '4px', fontWeight: '800', fontSize: '0.76rem' }}>LOGGED & PENDING ASSIGNMENT</span></p>
                
                <div style={{ marginTop: '0.75rem', background: '#fffbeb', border: '1px solid #fde68a', borderRadius: '6px', padding: '0.65rem', fontSize: '0.78rem', color: '#92400e', lineHeight: '1.45' }}>
                  <strong>Operational Safety Notice:</strong> Submission confirms receipt in the dispatch queue. Rescue teams are dispatched based on rising water levels and sector priorities. Move to high ground immediately, conserve your mobile battery, and dial <strong>112</strong> or <strong>1078</strong> if water continues to rise.
                </div>
              </div>

              <div style={{ display: 'flex', gap: '0.75rem', justifyContent: 'center', marginTop: '1.25rem' }}>
                <button
                  onClick={() => {
                    setSubmittedBeacon(null);
                    onClose();
                  }}
                  style={{ padding: '0.6rem 1.5rem', background: '#0f172a', color: '#fff', border: 'none', borderRadius: '6px', fontWeight: '800', cursor: 'pointer' }}
                >
                  Close & View Safe Zones Map
                </button>
                <button
                  onClick={() => setActiveView('helplines')}
                  style={{ padding: '0.6rem 1.25rem', background: '#f1f5f9', color: '#0f172a', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontWeight: '800', cursor: 'pointer' }}
                >
                  Call Control Room
                </button>
              </div>
            </div>
          ) : (
            <form onSubmit={handleSubmitSOS} style={{ marginTop: '1rem', display: 'flex', flexDirection: 'column', gap: '1rem' }}>
              {error && (
                <div style={{ background: '#fee2e2', border: '1px solid #f87171', borderRadius: '6px', padding: '0.6rem', color: '#991b1b', fontSize: '0.8rem', fontWeight: '700' }}>
                  ⚠️ {error}
                </div>
              )}

              {/* Section 1: Location & Coordinates */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#dc2626', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 1: WHERE ARE YOU LOCATED?
                </span>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem' }}>
                  <div>
                    <label style={{ display: 'block', fontSize: '0.76rem', fontWeight: '800', color: '#334155', marginBottom: '0.25rem' }}>
                      Taluka Jurisdiction *
                    </label>
                    <select
                      value={formData.talukaId}
                      onChange={(e) => setFormData({ ...formData, talukaId: e.target.value, talukaName: TALUKAS_CONFIG[e.target.value]?.name || 'Chiplun' })}
                      style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', fontWeight: '700', background: '#fff' }}
                    >
                      {Object.values(TALUKAS_CONFIG).map((t) => (
                        <option key={t.id} value={t.id}>{t.name} ({t.marathi})</option>
                      ))}
                    </select>
                  </div>

                  <div>
                    <label style={{ display: 'block', fontSize: '0.76rem', fontWeight: '800', color: '#334155', marginBottom: '0.25rem' }}>
                      Contact Phone *
                    </label>
                    <input
                      type="tel"
                      required
                      placeholder="e.g. 9823012345"
                      value={formData.phone}
                      onChange={(e) => setFormData({ ...formData, phone: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', background: '#fff' }}
                    />
                  </div>
                </div>

                <div style={{ marginTop: '0.75rem' }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.25rem' }}>
                    <label style={{ fontSize: '0.76rem', fontWeight: '800', color: '#334155' }}>
                      Exact Landmark & Address *
                    </label>
                    <button
                      type="button"
                      onClick={handleAcquireGPS}
                      disabled={gpsState.acquiring}
                      style={{
                        background: gpsState.coords ? '#dcfce7' : '#f1f5f9',
                        color: gpsState.coords ? '#166534' : '#0f172a',
                        border: `1px solid ${gpsState.coords ? '#86efac' : '#cbd5e1'}`,
                        borderRadius: '4px',
                        padding: '0.2rem 0.5rem',
                        fontSize: '0.7rem',
                        fontWeight: '800',
                        cursor: gpsState.acquiring ? 'wait' : 'pointer',
                        display: 'flex',
                        alignItems: 'center',
                        gap: '0.25rem'
                      }}
                    >
                      <MapPin size={12} />
                      {gpsState.acquiring ? 'Locating GPS...' : (gpsState.coords ? '✓ GPS Acquired' : 'Use Current GPS')}
                    </button>
                  </div>
                  <input
                    type="text"
                    required
                    placeholder="e.g. Bazar Peth, 2nd Floor Above Laxmi Medical, Near Vashishti Bridge"
                    value={formData.landmark}
                    onChange={(e) => setFormData({ ...formData, landmark: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', background: '#fff' }}
                  />
                  {gpsState.coords && (
                    <p style={{ fontSize: '0.7rem', color: '#166534', marginTop: '0.25rem', fontFamily: 'monospace' }}>
                      GPS Coordinates Attached: {gpsState.coords.lat.toFixed(4)}, {gpsState.coords.long.toFixed(4)}
                    </p>
                  )}
                  {gpsState.error && (
                    <p style={{ fontSize: '0.7rem', color: '#dc2626', marginTop: '0.25rem' }}>
                      {gpsState.error}
                    </p>
                  )}
                </div>
              </div>

              {/* Section 2: Water Level & Stranded Count */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#dc2626', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 2: RESCUE TRIAGE DETAILS
                </span>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem' }}>
                  <div>
                    <label style={{ display: 'block', fontSize: '0.76rem', fontWeight: '800', color: '#334155', marginBottom: '0.25rem' }}>
                      Persons Stranded (Count) *
                    </label>
                    <input
                      type="number"
                      min="1"
                      max="100"
                      value={formData.victimCount}
                      onChange={(e) => setFormData({ ...formData, victimCount: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', background: '#fff' }}
                    />
                  </div>

                  <div>
                    <label style={{ display: 'block', fontSize: '0.76rem', fontWeight: '800', color: '#334155', marginBottom: '0.25rem' }}>
                      Surrounding Water Level *
                    </label>
                    <select
                      value={formData.waterLevel}
                      onChange={(e) => setFormData({ ...formData, waterLevel: e.target.value })}
                      style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', fontWeight: '700', background: '#fff' }}
                    >
                      <option value="ANKLE_DEEP">Ankle Deep (Rising)</option>
                      <option value="KNEE_HIGH">Knee High (1 - 2 ft)</option>
                      <option value="WAIST_HIGH">Waist / Chest High (3 - 4 ft)</option>
                      <option value="FIRST_FLOOR_SUBMERGED">Ground Floor Submerged (6+ ft)</option>
                      <option value="ROOFTOP_STRANDED">Stranded on Rooftop / Upper Terrace</option>
                    </select>
                  </div>
                </div>
              </div>

              {/* Section 3: Special Needs & Caller Notes */}
              <div style={{ border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', background: '#fafaf9' }}>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#475569', letterSpacing: '0.5px', display: 'block', marginBottom: '0.6rem' }}>
                  SECTION 3: SPECIAL ASSISTANCE (OPTIONAL)
                </span>

                <div style={{ display: 'flex', gap: '1rem', flexWrap: 'wrap', fontSize: '0.78rem', color: '#1e293b' }}>
                  <label style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', cursor: 'pointer' }}>
                    <input
                      type="checkbox"
                      checked={formData.needsMedical}
                      onChange={(e) => setFormData({ ...formData, needsMedical: e.target.checked })}
                    />
                    Requires Immediate Medical Aid
                  </label>
                  <label style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', cursor: 'pointer' }}>
                    <input
                      type="checkbox"
                      checked={formData.hasElderlyOrInfants}
                      onChange={(e) => setFormData({ ...formData, hasElderlyOrInfants: e.target.checked })}
                    />
                    Elderly / Small Children Present
                  </label>
                  <label style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', cursor: 'pointer' }}>
                    <input
                      type="checkbox"
                      checked={formData.needsRescueBoat}
                      onChange={(e) => setFormData({ ...formData, needsRescueBoat: e.target.checked })}
                    />
                    Requires Rescue Boat / Lifejackets
                  </label>
                </div>

                <div style={{ marginTop: '0.75rem' }}>
                  <label style={{ display: 'block', fontSize: '0.76rem', fontWeight: '800', color: '#334155', marginBottom: '0.25rem' }}>
                    Caller Name or Situation Notes
                  </label>
                  <input
                    type="text"
                    placeholder="e.g. Caller: Rohan Sawant - Water rising 1 inch every 10 mins"
                    value={formData.notes}
                    onChange={(e) => setFormData({ ...formData, notes: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1.5px solid #cbd5e1', fontSize: '0.82rem', background: '#fff' }}
                  />
                </div>
              </div>

              <div style={{ marginTop: '0.25rem' }}>
                <button
                  type="submit"
                  disabled={submitting}
                  style={{
                    width: '100%',
                    background: submitting ? '#94a3b8' : '#dc2626',
                    color: '#ffffff',
                    padding: '0.85rem',
                    borderRadius: '6px',
                    border: 'none',
                    fontWeight: '900',
                    fontSize: '0.95rem',
                    cursor: submitting ? 'not-allowed' : 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    gap: '0.5rem',
                    boxShadow: '0 4px 6px -1px rgba(220, 38, 38, 0.4)'
                  }}
                >
                  <Send size={18} />
                  {submitting ? 'TRANSMITTING BEACON TO DISPATCH...' : 'TRANSMIT SOS BEACON TO CONTROL ROOM'}
                </button>
              </div>
            </form>
          )
        ) : (
          <div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.75rem', marginTop: '1rem' }}>
              {helplines.map((line, idx) => (
                <div
                  key={idx}
                  style={{
                    border: '1.5px solid #e2e8f0',
                    borderRadius: '8px',
                    padding: '0.85rem 1rem',
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    background: '#f8fafc',
                    transition: 'border-color 0.2s'
                  }}
                >
                  <div style={{ display: 'flex', alignItems: 'center', gap: '0.75rem' }}>
                    {line.icon}
                    <div>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                        <strong style={{ fontSize: '0.9rem', color: '#0f172a' }}>{line.title}</strong>
                        <span style={{ fontSize: '0.65rem', fontWeight: '800', background: '#e2e8f0', color: '#334155', padding: '0.15rem 0.4rem', borderRadius: '4px' }}>
                          {line.badge}
                        </span>
                      </div>
                      <p style={{ fontSize: '0.75rem', color: '#64748b', marginTop: '0.15rem' }}>{line.desc}</p>
                    </div>
                  </div>

                  <a
                    href={`tel:${line.tel}`}
                    style={{
                      background: '#dc2626',
                      color: '#ffffff',
                      padding: '0.5rem 0.9rem',
                      borderRadius: '6px',
                      fontWeight: '800',
                      fontSize: '0.85rem',
                      textDecoration: 'none',
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '0.35rem',
                      whiteSpace: 'nowrap'
                    }}
                  >
                    <PhoneCall size={14} />
                    {line.number}
                  </a>
                </div>
              ))}
            </div>

            <div style={{ marginTop: '1.25rem', padding: '0.85rem', background: '#fef2f2', border: '1px solid #fecaca', borderRadius: '6px' }}>
              <strong style={{ fontSize: '0.8rem', color: '#991b1b', display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                <AlertCircle size={15} /> Immediate Safety Action Steps:
              </strong>
              <ul style={{ fontSize: '0.75rem', color: '#7f1d1d', marginTop: '0.4rem', paddingLeft: '1.2rem', lineHeight: '1.5' }}>
                <li>Move to upper floors or designated elevated relief shelters immediately.</li>
                <li>Switch off main circuit breaker and gas cylinder valve.</li>
                <li>Do not attempt to drive or walk through moving flood water.</li>
                <li>Keep battery-powered phone, emergency torch, and vital medicine in a plastic pouch.</li>
              </ul>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};

