import React, { useState } from 'react';
import { ShieldAlert, Users, Phone, MapPin, Clock, CheckCircle2, UserCheck, Navigation } from 'lucide-react';
import { useAuthority } from '../../../context/AuthorityContext';

export const AuthoritySOSQueue = ({
  sosList = [],
  teams = [],
  onUpdateSOS,
  onAssignTeam,
  onNavigateToMap
}) => {
  const { currentAuthority } = useAuthority();
  const [selectedIncident, setSelectedIncident] = useState(null);
  const [assignTeamId, setAssignTeamId] = useState('');
  const [dispatchNotes, setDispatchNotes] = useState('');

  const handleStatusChange = async (sosId, newStatus) => {
    await onUpdateSOS(sosId, { status: newStatus, handled_by: currentAuthority.name });
  };

  const handleAssignSubmit = async (e) => {
    e.preventDefault();
    if (!selectedIncident || !assignTeamId) return;

    await onUpdateSOS(selectedIncident.id, {
      status: 'ASSIGNED',
      assigned_team_id: assignTeamId,
      notes: dispatchNotes || 'Rescue team assigned by Incident Commander',
      handled_by: currentAuthority.name
    });

    if (onAssignTeam) {
      await onAssignTeam(assignTeamId, {
        incident_id: selectedIncident.id,
        target_taluka_id: selectedIncident.talukaId,
        target_taluka: selectedIncident.taluka,
        assigned_by: currentAuthority.name,
        status: 'ASSIGNED'
      });
    }

    setSelectedIncident(null);
    setAssignTeamId('');
    setDispatchNotes('');
  };

  const pendingCount = sosList.filter(s => s.status === 'PENDING').length;
  const activeCount = sosList.filter(s => s.status === 'ACKNOWLEDGED' || s.status === 'ASSIGNED').length;

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem' }}>
        <div>
          <h2 className="auth-panel-title" style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', color: '#dc2626' }}>
            <ShieldAlert color="#dc2626" size={24} />
            Emergency Citizen SOS Incident Command
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            Real-time citizen distress beacon queue. Prioritized for immediate life-saving rescue dispatch.
          </p>
        </div>

        <div style={{ display: 'flex', gap: '0.6rem' }}>
          <span style={{ fontSize: '0.75rem', fontWeight: '800', background: '#fee2e2', color: '#991b1b', padding: '0.35rem 0.75rem', borderRadius: '6px', border: '1px solid #fecaca' }}>
            CRITICAL PENDING: {pendingCount}
          </span>
          <span style={{ fontSize: '0.75rem', fontWeight: '800', background: '#e0f2fe', color: '#0369a1', padding: '0.35rem 0.75rem', borderRadius: '6px', border: '1px solid #bae6fd' }}>
            ACTIVE RESCUES: {activeCount}
          </span>
        </div>
      </div>

      {/* SOS List */}
      <div style={{ display: 'flex', flexDirection: 'column', gap: '1rem', marginTop: '1.25rem' }}>
        {sosList.length === 0 ? (
          <div style={{ padding: '2.5rem', textAlign: 'center', background: '#f8fafc', borderRadius: '8px', border: '1.5px dashed #cbd5e1' }}>
            <CheckCircle2 size={36} color="#16a34a" style={{ margin: '0 auto 0.5rem auto' }} />
            <p style={{ fontWeight: '700', color: '#334155' }}>No active citizen distress beacons in this jurisdiction.</p>
            <p style={{ fontSize: '0.78rem', color: '#64748b', marginTop: '0.2rem' }}>All emergency response sectors are clear.</p>
          </div>
        ) : (
          sosList.map((sos) => {
            const isPending = sos.status === 'PENDING';
            const isAssigned = sos.status === 'ASSIGNED';
            const isResolved = sos.status === 'RESOLVED';
            const assignedTeam = teams.find(t => t.id === sos.assigned_team_id);

            return (
              <div
                key={sos.id}
                style={{
                  background: isPending ? '#fff5f5' : '#ffffff',
                  border: isPending ? '2px solid #ef4444' : '1.5px solid #cbd5e1',
                  borderRadius: '8px',
                  padding: '1.1rem',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: '0.75rem',
                  boxShadow: isPending ? '0 4px 12px rgba(220,38,38,0.1)' : '0 2px 4px rgba(0,0,0,0.03)'
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '0.5rem' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
                    <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', fontWeight: '800', background: isPending ? '#dc2626' : '#0284c7', color: '#ffffff', padding: '0.2rem 0.55rem', borderRadius: '4px' }}>
                      {sos.id}
                    </span>
                    <span style={{ fontSize: '0.75rem', fontWeight: '800', color: '#0f172a' }}>
                      {sos.taluka.toUpperCase()} SECTOR
                    </span>
                    <span style={{ fontSize: '0.7rem', color: '#64748b', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
                      <Clock size={12} /> {new Date(sos.timestamp).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}
                    </span>
                  </div>

                  <span
                    style={{
                      fontSize: '0.7rem',
                      fontWeight: '800',
                      padding: '0.2rem 0.6rem',
                      borderRadius: '4px',
                      background: isPending ? '#fee2e2' : (isAssigned ? '#e0f2fe' : (isResolved ? '#dcfce7' : '#fef3c7')),
                      color: isPending ? '#991b1b' : (isAssigned ? '#0369a1' : (isResolved ? '#166534' : '#92400e'))
                    }}
                  >
                    STATUS: {sos.status}
                  </span>
                </div>

                {/* Details Grid */}
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '0.75rem', background: '#f8fafc', padding: '0.85rem', borderRadius: '6px', border: '1px solid #e2e8f0' }}>
                  <div>
                    <span style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700', display: 'block' }}>VICTIMS TRAPPED</span>
                    <strong style={{ fontSize: '1.05rem', color: '#dc2626', display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                      <Users size={16} /> {sos.victim_count} Persons
                    </strong>
                  </div>

                  <div>
                    <span style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700', display: 'block' }}>WATER HEIGHT</span>
                    <strong style={{ fontSize: '0.95rem', color: '#0f172a' }}>
                      {sos.water_level}
                    </strong>
                  </div>

                  <div>
                    <span style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700', display: 'block' }}>GPS COORDINATES</span>
                    <strong style={{ fontSize: '0.82rem', fontFamily: 'var(--font-mono)', color: '#0284c7', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
                      <MapPin size={13} /> {sos.lat?.toFixed(4)}, {sos.long?.toFixed(4)}
                    </strong>
                  </div>

                  <div>
                    <span style={{ fontSize: '0.68rem', color: '#64748b', fontWeight: '700', display: 'block' }}>SPECIAL NEEDS / MEDICAL</span>
                    <strong style={{ fontSize: '0.82rem', color: '#b91c1c' }}>
                      {sos.special_needs || 'None'}
                    </strong>
                  </div>
                </div>

                {/* Address and Contact */}
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.5rem', fontSize: '0.78rem' }}>
                  <div style={{ color: '#334155' }}>
                    <strong>Location:</strong> {sos.address_description}
                  </div>
                  {sos.contact_phone && (
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.3rem', color: '#0369a1', fontWeight: '700' }}>
                      <Phone size={13} /> Call Citizen: <a href={`tel:${sos.contact_phone}`} style={{ color: 'inherit' }}>{sos.contact_phone}</a>
                    </div>
                  )}
                </div>

                {/* Assigned Team Info */}
                {assignedTeam && (
                  <div style={{ background: '#f0f9ff', border: '1px solid #bae6fd', borderRadius: '6px', padding: '0.55rem 0.85rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '0.75rem' }}>
                    <div>
                      <span style={{ color: '#0369a1', fontWeight: '800' }}>DISPATCHED RESOURCE: </span>
                      <strong style={{ color: '#0f172a' }}>{assignedTeam.name} ({assignedTeam.type})</strong>
                      <span style={{ color: '#64748b', marginLeft: '0.5rem' }}>Cmdr: {assignedTeam.commander}</span>
                    </div>
                    <span style={{ fontWeight: '700', color: '#0284c7' }}>EN ROUTE</span>
                  </div>
                )}

                {/* Action Buttons */}
                <div style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: '0.5rem', marginTop: '0.25rem', borderTop: '1px solid #f1f5f9', paddingTop: '0.65rem' }}>
                  {isPending && (
                    <button
                      onClick={() => handleStatusChange(sos.id, 'ACKNOWLEDGED')}
                      style={{ background: '#0284c7', color: '#ffffff', border: 'none', borderRadius: '4px', padding: '0.45rem 0.85rem', fontWeight: '800', fontSize: '0.75rem', cursor: 'pointer' }}
                    >
                      ACKNOWLEDGE BEACON
                    </button>
                  )}

                  <button
                    onClick={() => setSelectedIncident(sos)}
                    style={{ background: '#dc2626', color: '#ffffff', border: 'none', borderRadius: '4px', padding: '0.45rem 0.85rem', fontWeight: '800', fontSize: '0.75rem', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.3rem' }}
                  >
                    <UserCheck size={14} />
                    {assignedTeam ? 'REASSIGN RESCUE FORCE' : 'DISPATCH RESCUE TEAM'}
                  </button>

                  {/* Incident-to-Map Navigation */}
                  {onNavigateToMap && (
                    <button
                      onClick={() => onNavigateToMap(sos.taluka)}
                      style={{
                        background: '#f1f5f9',
                        color: '#0369a1',
                        border: '1px solid #cbd5e1',
                        borderRadius: '4px',
                        padding: '0.45rem 0.85rem',
                        fontWeight: '700',
                        fontSize: '0.75rem',
                        cursor: 'pointer',
                        display: 'flex',
                        alignItems: 'center',
                        gap: '0.3rem'
                      }}
                      title="Switch to Tactical GIS Map focused on this taluka sector"
                    >
                      <Navigation size={13} />
                      <span>View Sector on Map</span>
                    </button>
                  )}

                  {sos.lat && sos.long && (
                    <a
                      href={`https://www.google.com/maps/search/?api=1&query=${sos.lat},${sos.long}`}
                      target="_blank"
                      rel="noopener noreferrer"
                      style={{
                        fontSize: '0.75rem',
                        fontWeight: '700',
                        color: '#0284c7',
                        textDecoration: 'none',
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: '0.25rem',
                        padding: '0.45rem 0.65rem',
                        borderRadius: '4px',
                        background: '#f0f9ff',
                        border: '1px solid #bae6fd'
                      }}
                      title="Open precise GPS coordinates in satellite view"
                    >
                      <MapPin size={12} />
                      <span>GPS Satellite</span>
                    </a>
                  )}

                  {!isResolved ? (
                    <button
                      onClick={() => handleStatusChange(sos.id, 'RESOLVED')}
                      style={{ background: '#16a34a', color: '#ffffff', border: 'none', borderRadius: '4px', padding: '0.45rem 0.85rem', fontWeight: '800', fontSize: '0.75rem', cursor: 'pointer', marginLeft: 'auto' }}
                    >
                      MARK RESCUED & RESOLVED
                    </button>
                  ) : (
                    <span style={{ fontSize: '0.75rem', color: '#16a34a', fontWeight: '800', display: 'flex', alignItems: 'center', gap: '0.3rem', marginLeft: 'auto' }}>
                      <CheckCircle2 size={15} /> Rescue Operation Closed
                    </span>
                  )}
                </div>
              </div>
            );
          })
        )}
      </div>

      {/* DISPATCH TEAM MODAL */}
      {selectedIncident && (
        <div className="modal-overlay" onClick={() => setSelectedIncident(null)}>
          <div className="modal-content-card" onClick={(e) => e.stopPropagation()} style={{ maxWidth: '520px' }}>
            <div className="modal-header">
              <h3 style={{ fontSize: '1.15rem', fontWeight: '800', color: '#0f172a' }}>
                Dispatch Rescue Force to {selectedIncident.id} ({selectedIncident.taluka})
              </h3>
              <button className="modal-close-btn" onClick={() => setSelectedIncident(null)}>✕</button>
            </div>

            <form onSubmit={handleAssignSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem', marginTop: '1rem' }}>
              <div style={{ background: '#fef2f2', border: '1px solid #fecaca', padding: '0.75rem', borderRadius: '6px' }}>
                <strong style={{ fontSize: '0.82rem', color: '#991b1b', display: 'block' }}>
                  Incident: {selectedIncident.victim_count} victims trapped at {selectedIncident.address_description}
                </strong>
                <span style={{ fontSize: '0.75rem', color: '#7f1d1d' }}>
                  Water Level: {selectedIncident.water_level} | Special: {selectedIncident.special_needs}
                </span>
              </div>

              <div>
                <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.3rem' }}>
                  Select Rescue Unit to Mobilize:
                </label>
                <select
                  required
                  value={assignTeamId}
                  onChange={(e) => setAssignTeamId(e.target.value)}
                  style={{ width: '100%', padding: '0.55rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem', fontWeight: '700' }}
                >
                  <option value="">-- Choose Unit --</option>
                  {teams.map((t) => (
                    <option key={t.id} value={t.id}>
                      {t.name} ({t.type}) — {t.personnel} personnel, {t.boats} boats (Current: {t.current_taluka})
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.3rem' }}>
                  Tactical Instructions / Deployment Route:
                </label>
                <textarea
                  rows={3}
                  placeholder="e.g. Approach via Elevated Bypass Road; Deploy motorized inflatable boat at Ghat junction..."
                  value={dispatchNotes}
                  onChange={(e) => setDispatchNotes(e.target.value)}
                  style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.82rem' }}
                />
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem', marginTop: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => setSelectedIncident(null)}
                  style={{ padding: '0.5rem 1rem', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '6px', fontWeight: '700', fontSize: '0.8rem', cursor: 'pointer' }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  style={{ padding: '0.5rem 1.2rem', background: '#dc2626', color: '#ffffff', border: 'none', borderRadius: '6px', fontWeight: '800', fontSize: '0.8rem', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.3rem' }}
                >
                  CONFIRM FORCE DISPATCH
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
