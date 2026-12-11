import React, { useState } from 'react';
import { Users, Anchor, Truck, ArrowRight, ShieldCheck, MapPin, CheckCircle2 } from 'lucide-react';
import { updateShelterOccupancy, assignResourceTeam } from '../../../services/api';
import { useAuthority } from '../../../context/AuthorityContext';

export const ResourceAllocation = ({
  shelters = [],
  teams = [],
  talukas = [],
  onRefreshData = () => {}
}) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();
  const [selectedTeam, setSelectedTeam] = useState(teams[0]?.id || 'RES-01');
  const [targetTaluka, setTargetTaluka] = useState(isTalukaAuthority() ? currentAuthority.talukaId : 'Chiplun');
  const [dispatching, setDispatching] = useState(false);
  const [dispatchMsg, setDispatchMsg] = useState(null);

  const handleOccupancy = async (shelterId, delta) => {
    try {
      await updateShelterOccupancy(shelterId, delta);
      onRefreshData();
    } catch (err) {
      console.error('Shelter update error:', err);
    }
  };

  const handleDispatch = async () => {
    setDispatching(true);
    try {
      const tObj = talukas.find(t => t.id === targetTaluka.toLowerCase() || t.name.toLowerCase() === targetTaluka.toLowerCase());
      const destName = tObj?.name || targetTaluka;
      const destId = tObj?.id || targetTaluka.toLowerCase();

      await assignResourceTeam(selectedTeam, {
        target_taluka_id: destId,
        target_taluka: destName,
        assigned_by: currentAuthority.name,
        status: 'DEPLOYED'
      });

      setDispatchMsg(`Unit successfully ordered to advance to ${destName}. Tactical Map & resource rosters updated.`);
      onRefreshData();
      setTimeout(() => setDispatchMsg(null), 3500);
    } catch (err) {
      console.error('Dispatch error:', err);
      alert('Failed to dispatch team.');
    } finally {
      setDispatching(false);
    }
  };

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header">
        <div>
          <h2 className="auth-panel-title">
            <Users color="#10b981" size={22} />
            Resource Allocation & Force Mobilization Command
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            {isDistrictAuthority()
              ? 'District-wide strategic command: coordinate SDRF, NDRF, medical units, and water tankers across all 9 Talukas.'
              : `Manage emergency resources stationed or deployed within ${currentAuthority.jurisdiction || 'your Taluka'}.`}
          </p>
        </div>
      </div>

      {dispatchMsg && (
        <div style={{ background: '#f0fdf4', border: '1.5px solid #86efac', color: '#166534', padding: '0.75rem 1rem', borderRadius: '6px', marginBottom: '1.25rem', fontSize: '0.82rem', display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
          <CheckCircle2 size={16} color="#16a34a" />
          <span>{dispatchMsg}</span>
        </div>
      )}

      {/* DISPATCH COMMAND BAR (Available to District or permitted Taluka) */}
      <div style={{ background: '#f8fafc', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1.25rem', marginBottom: '1.5rem' }}>
        <h3 style={{ fontSize: '0.88rem', color: '#0284c7', fontFamily: 'var(--font-mono)', marginBottom: '0.75rem', display: 'flex', alignItems: 'center', gap: '0.4rem', fontWeight: '800' }}>
          <Truck size={16} /> QUICK FORCE DISPATCH ORDERS
        </h3>

        <div style={{ display: 'flex', gap: '1rem', alignItems: 'center', flexWrap: 'wrap' }}>
          <div style={{ flex: 1, minWidth: '220px' }}>
            <label style={{ fontSize: '0.75rem', color: '#475569', display: 'block', marginBottom: '0.25rem', fontWeight: '700' }}>Select Rescue Unit:</label>
            <select
              value={selectedTeam}
              onChange={(e) => setSelectedTeam(e.target.value)}
              style={{ width: '100%', background: '#ffffff', border: '1.5px solid #0f172a', color: '#0f172a', padding: '0.5rem', borderRadius: '6px', fontSize: '0.82rem', fontWeight: '700' }}
            >
              {teams.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.name} (Current: {t.current_taluka})
                </option>
              ))}
            </select>
          </div>

          <div style={{ flex: 1, minWidth: '200px' }}>
            <label style={{ fontSize: '0.75rem', color: '#475569', display: 'block', marginBottom: '0.25rem', fontWeight: '700' }}>Destination Sector:</label>
            <select
              disabled={isTalukaAuthority()}
              value={targetTaluka}
              onChange={(e) => setTargetTaluka(e.target.value)}
              style={{ width: '100%', background: '#ffffff', border: '1.5px solid #0f172a', color: '#0f172a', padding: '0.5rem', borderRadius: '6px', fontSize: '0.82rem', fontWeight: '700' }}
            >
              {talukas.map((t) => (
                <option key={t.id || t.name} value={t.id || t.name}>
                  Sector {t.name}
                </option>
              ))}
            </select>
          </div>

          <div style={{ alignSelf: 'flex-end' }}>
            <button
              onClick={handleDispatch}
              disabled={dispatching || teams.length === 0}
              style={{
                background: '#0284c7',
                color: '#ffffff',
                border: 'none',
                borderRadius: '6px',
                padding: '0.55rem 1.25rem',
                fontWeight: '800',
                fontSize: '0.82rem',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                gap: '0.4rem',
                boxShadow: '0 2px 6px rgba(2, 132, 199, 0.3)'
              }}
            >
              <ArrowRight size={15} />
              {dispatching ? 'Transmitting...' : 'DISPATCH FORCE'}
            </button>
          </div>
        </div>
      </div>

      {/* TEAMS STATUS GRID */}
      <h3 style={{ fontSize: '0.88rem', color: '#0f172a', fontFamily: 'var(--font-mono)', marginBottom: '0.75rem', display: 'flex', alignItems: 'center', gap: '0.4rem', fontWeight: '800' }}>
        <Anchor size={16} color="#0284c7" /> DEPLOYED TACTICAL UNITS
      </h3>

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(300px, 1fr))', gap: '1rem', marginBottom: '2rem' }}>
        {teams.length === 0 ? (
          <p style={{ color: '#64748b', fontSize: '0.82rem' }}>No tactical units assigned to this jurisdiction.</p>
        ) : (
          teams.map((t) => (
            <div key={t.id} style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', background: '#e0f2fe', color: '#0369a1', padding: '0.15rem 0.4rem', borderRadius: '4px', fontWeight: '700' }}>
                    {t.id}
                  </span>
                  <h4 style={{ fontSize: '0.95rem', fontWeight: '800', color: '#0f172a', marginTop: '0.3rem' }}>
                    {t.name}
                  </h4>
                </div>
                <span style={{ fontSize: '0.72rem', fontWeight: '800', color: '#059669', background: '#ecfdf5', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                  📍 {t.current_taluka}
                </span>
              </div>

              <div style={{ fontSize: '0.78rem', color: '#475569', marginTop: '0.5rem', display: 'flex', flexDirection: 'column', gap: '0.2rem' }}>
                <div>Personnel: <strong style={{ color: '#0f172a' }}>{t.personnel} Responders</strong></div>
                <div>Rescue Boats: <strong style={{ color: '#0f172a' }}>{t.boats} Units</strong></div>
                <div>Gear: <span>{t.equipment}</span></div>
                <div>Commander: <span style={{ color: '#334155' }}>{t.commander}</span></div>
                {t.assigned_incident_id && (
                  <div style={{ color: '#b91c1c', fontWeight: '700' }}>Assigned to Incident: {t.assigned_incident_id}</div>
                )}
              </div>

              <div style={{ marginTop: '0.75rem', paddingTop: '0.5rem', borderTop: '1px solid #e2e8f0', fontSize: '0.75rem', color: '#0284c7', fontWeight: '800' }}>
                Status: {t.status_label || t.status}
              </div>
            </div>
          ))
        )}
      </div>

      {/* RELIEF SHELTERS MANAGEMENT */}
      <h3 style={{ fontSize: '0.88rem', color: '#0f172a', fontFamily: 'var(--font-mono)', marginBottom: '0.75rem', display: 'flex', alignItems: 'center', gap: '0.4rem', fontWeight: '800' }}>
        <ShieldCheck size={16} color="#10b981" /> RELIEF SHELTER CAPACITIES
      </h3>

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '1rem' }}>
        {shelters.map((s) => {
          const cap = s.capacity || s.total_capacity || 100;
          const occ = Math.round(((s.occupied_beds || 0) / cap) * 100);
          return (
            <div key={s.id} style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '8px', padding: '1rem', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                <div>
                  <strong style={{ fontSize: '0.92rem', color: '#0f172a' }}>{s.name}</strong>
                  <div style={{ fontSize: '0.75rem', color: '#64748b', display: 'flex', alignItems: 'center', gap: '0.3rem', marginTop: '0.15rem' }}>
                    <MapPin size={12} color="#0284c7" /> {s.address} ({s.taluka})
                  </div>
                </div>
                <span style={{ fontSize: '0.7rem', fontWeight: '800', background: occ > 80 ? '#fee2e2' : '#ecfdf5', color: occ > 80 ? '#dc2626' : '#059669', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                  {occ}% FULL
                </span>
              </div>

              <div style={{ marginTop: '0.75rem' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.72rem', color: '#64748b', marginBottom: '0.25rem' }}>
                  <span>Bed Count:</span>
                  <strong style={{ color: '#0f172a' }}>{s.occupied_beds || 0} / {cap} Beds</strong>
                </div>
                <div style={{ width: '100%', height: '6px', background: '#e2e8f0', borderRadius: '3px', overflow: 'hidden' }}>
                  <div style={{ width: `${occ}%`, height: '100%', background: occ > 80 ? '#dc2626' : '#10b981', borderRadius: '3px' }} />
                </div>
              </div>

              {/* Adjust Bed Occupancy Controls */}
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '0.85rem', paddingTop: '0.6rem', borderTop: '1px solid #e2e8f0' }}>
                <span style={{ fontSize: '0.72rem', color: '#64748b', fontWeight: '600' }}>Adjust Admitted:</span>
                <div style={{ display: 'flex', gap: '0.4rem' }}>
                  <button
                    onClick={() => handleOccupancy(s.id, -10)}
                    disabled={(s.occupied_beds || 0) <= 0}
                    style={{ background: '#f1f5f9', color: '#0f172a', border: '1px solid #cbd5e1', borderRadius: '4px', padding: '0.2rem 0.6rem', fontSize: '0.75rem', cursor: 'pointer', fontWeight: '700' }}
                  >
                    -10
                  </button>
                  <button
                    onClick={() => handleOccupancy(s.id, +10)}
                    disabled={(s.occupied_beds || 0) >= cap}
                    style={{ background: '#0284c7', color: '#ffffff', border: 'none', borderRadius: '4px', padding: '0.2rem 0.6rem', fontSize: '0.75rem', fontWeight: '800', cursor: 'pointer' }}
                  >
                    +10
                  </button>
                </div>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
};
