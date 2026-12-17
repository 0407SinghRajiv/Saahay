import React, { useState, useEffect } from 'react';
import { X, MapPin, Upload, CheckCircle2, AlertTriangle, Loader2, ShieldAlert } from 'lucide-react';
import { submitIncidentReport } from '../../../services/api';
import { uploadIncidentEvidencePhoto } from '../../../services/incidentService';
import { supabase } from '../../../services/supabaseClient';

const CITIZEN_INCIDENT_CATEGORIES = [
  'Flood',
  'Rising River Water',
  'River Overflow',
  'Water Entering Residential Areas',
  'Flash Flood',
  'Flooding Near Bridges',
  'Waterlogging',
  'Road Blocked',
  'Landslide',
  'Bridge Damage',
  'Power Outage',
  'Potholes',
  'Other'
];

export const ReportIncidentModal = ({
  isOpen,
  onClose,
  talukas = [],
  defaultTaluka = 'Chiplun',
  userLocation = null,
  currentUser = null,
  onIncidentSubmitted = () => {}
}) => {
  const findCoords = (talukaName) => {
    const match = talukas.find((t) => String(t.name || '').toLowerCase() === String(talukaName || '').toLowerCase());
    return match ? { lat: Number(match.lat), long: Number(match.long) } : { lat: 17.53, long: 73.52 };
  };

  const [category, setCategory] = useState('Flood');
  const [severity, setSeverity] = useState('Moderate');
  const [taluka, setTaluka] = useState(defaultTaluka || 'Chiplun');
  const [locationText, setLocationText] = useState('');
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [lat, setLat] = useState(() => (userLocation?.lat ? String(userLocation.lat) : String(findCoords(defaultTaluka).lat)));
  const [lng, setLng] = useState(() => (userLocation?.lng ? String(userLocation.lng) : String(findCoords(defaultTaluka).long)));
  const [isGeoVerified, setIsGeoVerified] = useState(Boolean(userLocation?.lat && userLocation?.lng));
  const [photoFile, setPhotoFile] = useState(null);
  const [gpsLoading, setGpsLoading] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [resultState, setResultState] = useState(null);

  useEffect(() => {
    if (!isOpen) return;
    setTaluka(defaultTaluka || 'Chiplun');
    if (userLocation?.lat && userLocation?.lng) {
      setLat(String(Number(userLocation.lat).toFixed(5)));
      setLng(String(Number(userLocation.lng).toFixed(5)));
      setIsGeoVerified(true);
    } else {
      const c = findCoords(defaultTaluka);
      setLat(String(c.lat));
      setLng(String(c.long));
      setIsGeoVerified(false);
    }
    setErrorMsg('');
    setResultState(null);
  }, [isOpen, defaultTaluka]); // eslint-disable-line react-hooks/exhaustive-deps

  if (!isOpen) return null;

  const handleUseGps = () => {
    if (!navigator?.geolocation) {
      setErrorMsg('Browser geolocation is unavailable.');
      return;
    }
    setGpsLoading(true);
    setErrorMsg('');
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLat(String(Number(pos.coords.latitude).toFixed(6)));
        setLng(String(Number(pos.coords.longitude).toFixed(6)));
        setIsGeoVerified(true);
        setGpsLoading(false);
      },
      (err) => {
        setErrorMsg(`Could not lock GPS: ${err.message}`);
        setGpsLoading(false);
      },
      { enableHighAccuracy: true, timeout: 8000 }
    );
  };

  const handleTalukaChange = (nextTaluka) => {
    setTaluka(nextTaluka);
    if (!isGeoVerified) {
      const c = findCoords(nextTaluka);
      setLat(String(c.lat));
      setLng(String(c.long));
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMsg('');

    const cleanDesc = description.trim();
    const cleanLoc = locationText.trim();
    if (!cleanDesc) {
      setErrorMsg('Please describe what you observe at the location.');
      return;
    }

    const latNum = Number(lat);
    const lngNum = Number(lng);
    if (!Number.isFinite(latNum) || !Number.isFinite(lngNum) || (latNum === 0 && lngNum === 0)) {
      setErrorMsg('Valid non-zero GPS coordinates are required.');
      return;
    }

    setSubmitting(true);
    try {
      let uploaded = { photoPath: '', photoUrl: '' };
      if (photoFile) {
        uploaded = await uploadIncidentEvidencePhoto(photoFile, currentUser?.id || 'web-citizen');
      }

      let accessToken = null;
      try {
        const { data: { session } } = await supabase.auth.getSession();
        accessToken = session?.access_token || null;
      } catch {
        accessToken = null;
      }

      const clientReqId = `web-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
      const payload = {
        user_id: currentUser?.id || 'web-citizen-anon',
        submitted_by: currentUser?.name || currentUser?.email || 'Web Citizen',
        category,
        title: title.trim() || `${category} near ${cleanLoc || taluka}`,
        description: cleanDesc,
        severity,
        taluka,
        talukaId: taluka.toLowerCase(),
        location: cleanLoc || `${taluka} Sector`,
        lat: latNum,
        long: lngNum,
        is_geo_verified: isGeoVerified,
        photo_path: uploaded.photoPath,
        photo_url: uploaded.photoUrl,
        photo_captured_at: photoFile ? new Date().toISOString() : null,
        client_request_id: clientReqId
      };

      const res = await submitIncidentReport(payload, accessToken);
      setResultState(res);
      if (res?.incident) {
        await onIncidentSubmitted(res);
      }
    } catch (err) {
      const detail = err?.response?.data?.detail || err?.message || 'Failed to submit incident report.';
      setErrorMsg(String(detail));
    } finally {
      setSubmitting(false);
    }
  };

  const resetForm = () => {
    setTitle('');
    setDescription('');
    setLocationText('');
    setPhotoFile(null);
    setResultState(null);
    setErrorMsg('');
  };

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(15, 23, 42, 0.7)',
        backdropFilter: 'blur(3px)',
        zIndex: 9999,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: '1rem'
      }}
    >
      <div
        style={{
          background: '#ffffff',
          borderRadius: '12px',
          maxWidth: '560px',
          width: '100%',
          maxHeight: '92vh',
          overflowY: 'auto',
          padding: '1.4rem',
          border: '1px solid #cbd5e1',
          boxShadow: '0 20px 30px rgba(15, 23, 42, 0.25)'
        }}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
            <ShieldAlert size={20} color="#dc2626" />
            <h3 style={{ margin: 0, fontSize: '1.08rem', fontWeight: '800', color: '#0f172a' }}>
              Report Local Incident
            </h3>
          </div>
          <button
            type="button"
            onClick={onClose}
            style={{ background: 'transparent', border: 'none', cursor: 'pointer', color: '#64748b' }}
            aria-label="Close Report Modal"
          >
            <X size={20} />
          </button>
        </div>

        {resultState ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem' }}>
            <div
              style={{
                background: resultState.duplicate_prevented
                  ? '#fffbeb'
                  : resultState.classification?.public_map_visible
                    ? '#fef2f2'
                    : '#f0fdf4',
                border: `1.5px solid ${
                  resultState.duplicate_prevented
                    ? '#fcd34d'
                    : resultState.classification?.public_map_visible
                      ? '#fca5a5'
                      : '#86efac'
                }`,
                borderRadius: '10px',
                padding: '1rem'
              }}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', marginBottom: '0.4rem' }}>
                <CheckCircle2
                  size={20}
                  color={resultState.classification?.public_map_visible ? '#dc2626' : '#16a34a'}
                />
                <strong style={{ fontSize: '0.95rem', color: '#0f172a' }}>
                  {resultState.duplicate_prevented
                    ? 'Duplicate Report Already Active'
                    : resultState.classification?.public_map_visible
                      ? 'Flood Emergency Published on Citizen Map'
                      : 'Report Submitted for Verification'}
                </strong>
              </div>
              <p style={{ margin: 0, fontSize: '0.82rem', color: '#334155', lineHeight: 1.45 }}>
                {resultState.duplicate_prevented
                  ? resultState.message
                  : resultState.classification?.public_map_visible
                    ? 'SAHAAY classified this report as a flood emergency and plotted it directly on the live Citizen Emergency Map.'
                    : 'This report has been saved and queued for citizen verification and authority review before public mapping.'}
              </p>
              {resultState.incident?.reference_id && (
                <div style={{ marginTop: '0.5rem', fontSize: '0.75rem', color: '#64748b', fontWeight: '700' }}>
                  Reference ID: {resultState.incident.reference_id} • Status: {resultState.incident.status}
                </div>
              )}
            </div>

            <div style={{ display: 'flex', gap: '0.6rem', justifyContent: 'flex-end' }}>
              <button
                type="button"
                onClick={resetForm}
                style={{
                  background: '#f1f5f9',
                  color: '#0f172a',
                  border: '1px solid #cbd5e1',
                  borderRadius: '6px',
                  padding: '0.5rem 0.9rem',
                  fontSize: '0.8rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                Submit Another
              </button>
              <button
                type="button"
                onClick={onClose}
                style={{
                  background: '#0f172a',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  padding: '0.5rem 1rem',
                  fontSize: '0.8rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                Done
              </button>
            </div>
          </div>
        ) : (
          <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem' }}>
            <div style={{ fontSize: '0.76rem', color: '#475569', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: '8px', padding: '0.6rem 0.75rem' }}>
              Describe what you observe along with location and photo. Flood-related emergencies are automatically published to the citizen map by the server.
            </div>

            {errorMsg && (
              <div style={{ display: 'flex', alignItems: 'center', gap: '0.45rem', background: '#fef2f2', border: '1px solid #fca5a5', color: '#991b1b', borderRadius: '6px', padding: '0.55rem 0.75rem', fontSize: '0.78rem', fontWeight: '600' }}>
                <AlertTriangle size={15} />
                <span>{errorMsg}</span>
              </div>
            )}

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.7rem' }}>
              <div>
                <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                  Incident Category *
                </label>
                <select
                  value={category}
                  onChange={(e) => setCategory(e.target.value)}
                  style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem' }}
                >
                  {CITIZEN_INCIDENT_CATEGORIES.map((c) => (
                    <option key={c} value={c}>{c}</option>
                  ))}
                </select>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                  Observed Severity
                </label>
                <select
                  value={severity}
                  onChange={(e) => setSeverity(e.target.value)}
                  style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem' }}
                >
                  {['Low', 'Moderate', 'High', 'Critical'].map((s) => (
                    <option key={s} value={s}>{s}</option>
                  ))}
                </select>
              </div>
            </div>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.7rem' }}>
              <div>
                <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                  Taluka *
                </label>
                <select
                  value={taluka}
                  onChange={(e) => handleTalukaChange(e.target.value)}
                  style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem' }}
                >
                  {talukas.map((t) => (
                    <option key={t.name} value={t.name}>{t.name}</option>
                  ))}
                </select>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                  Location / Landmark
                </label>
                <input
                  type="text"
                  value={locationText}
                  onChange={(e) => setLocationText(e.target.value)}
                  placeholder="e.g., Near Chinchnaka river bank"
                  style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem' }}
                />
              </div>
            </div>

            <div>
              <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                Short Title
              </label>
              <input
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="e.g., Rising river water at Chinchnaka"
                style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem' }}
              />
            </div>

            <div>
              <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                Observation Details *
              </label>
              <textarea
                rows={3}
                required
                value={description}
                onChange={(e) => setDescription(e.target.value)}
                placeholder="Describe what you see clearly (e.g., Flood water is rising near Chinchnaka.)"
                style={{ width: '100%', padding: '0.5rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.82rem', resize: 'vertical' }}
              />
            </div>

            <div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.25rem' }}>
                <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155' }}>
                  Incident Coordinates *
                </label>
                <button
                  type="button"
                  onClick={handleUseGps}
                  disabled={gpsLoading}
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: '0.3rem',
                    background: '#eff6ff',
                    border: '1px solid #93c5fd',
                    color: '#1d4ed8',
                    borderRadius: '5px',
                    padding: '0.2rem 0.5rem',
                    fontSize: '0.7rem',
                    fontWeight: '700',
                    cursor: 'pointer'
                  }}
                >
                  <MapPin size={12} />
                  <span>{gpsLoading ? 'Locating...' : 'Use Live GPS'}</span>
                </button>
              </div>
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.7rem' }}>
                <input
                  type="number"
                  step="any"
                  required
                  value={lat}
                  onChange={(e) => setLat(e.target.value)}
                  placeholder="Latitude"
                  style={{ width: '100%', padding: '0.45rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.8rem' }}
                />
                <input
                  type="number"
                  step="any"
                  required
                  value={lng}
                  onChange={(e) => setLng(e.target.value)}
                  placeholder="Longitude"
                  style={{ width: '100%', padding: '0.45rem', borderRadius: '6px', border: '1px solid #cbd5e1', fontSize: '0.8rem' }}
                />
              </div>
            </div>

            <div>
              <label style={{ display: 'block', fontSize: '0.75rem', fontWeight: '700', color: '#334155', marginBottom: '0.25rem' }}>
                Field Photograph (Optional)
              </label>
              <label
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '0.5rem',
                  border: '1px dashed #94a3b8',
                  borderRadius: '6px',
                  padding: '0.55rem 0.75rem',
                  fontSize: '0.78rem',
                  color: '#475569',
                  cursor: 'pointer',
                  background: '#f8fafc'
                }}
              >
                <Upload size={15} />
                <span>{photoFile ? photoFile.name : 'Choose an incident photograph'}</span>
                <input
                  type="file"
                  accept="image/*"
                  style={{ display: 'none' }}
                  onChange={(e) => setPhotoFile(e.target.files?.[0] || null)}
                />
              </label>
            </div>

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.6rem', marginTop: '0.35rem' }}>
              <button
                type="button"
                onClick={onClose}
                style={{
                  background: '#f1f5f9',
                  color: '#475569',
                  border: 'none',
                  borderRadius: '6px',
                  padding: '0.55rem 1rem',
                  fontSize: '0.82rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={submitting}
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '0.4rem',
                  background: '#dc2626',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  padding: '0.55rem 1.15rem',
                  fontSize: '0.82rem',
                  fontWeight: '800',
                  cursor: submitting ? 'not-allowed' : 'pointer'
                }}
              >
                {submitting && <Loader2 size={14} className="spin" />}
                <span>{submitting ? 'Submitting...' : 'Submit Incident Report'}</span>
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
};
