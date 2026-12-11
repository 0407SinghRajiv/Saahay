import React from 'react';
import { ShieldCheck, MapPin, Phone, Users, CheckCircle, Navigation, AlertTriangle, XCircle } from 'lucide-react';

export const SafeZoneList = ({ shelters = [], currentTaluka = 'Chiplun', onOpenEvacuationRoute = null }) => {
  const filteredShelters = shelters.filter((s) => {
    const isTalukaMatch = (s.taluka || '').toLowerCase() === currentTaluka.toLowerCase();
    const isClosed = (s.status || '').toLowerCase() === 'closed';
    return isTalukaMatch && !isClosed;
  });

  const getStatusBadge = (status) => {
    const st = (status || '').toLowerCase();
    if (st.includes('full')) {
      return (
        <span style={{ fontSize: '0.7rem', fontWeight: '700', background: '#fef2f2', color: '#991b1b', border: '1px solid #fecaca', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
          ● Full Capacity
        </span>
      );
    }
    if (st.includes('temp') || st.includes('unavailable')) {
      return (
        <span style={{ fontSize: '0.7rem', fontWeight: '700', background: '#fffbeb', color: '#92400e', border: '1px solid #fde68a', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
          ⚠️ Temp Unavailable
        </span>
      );
    }
    if (st.includes('close')) {
      return (
        <span style={{ fontSize: '0.7rem', fontWeight: '700', background: '#f1f5f9', color: '#475569', border: '1px solid #e2e8f0', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
          ○ Closed
        </span>
      );
    }
    return (
      <span style={{ fontSize: '0.7rem', fontWeight: '700', background: '#ecfdf5', color: '#065f46', border: '1px solid #a7f3d0', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
        ● Accepting Evacuees
      </span>
    );
  };

  return (
    <div style={{ background: '#ffffff', border: '1px solid #e2e8f0', borderRadius: '12px', padding: '1.5rem', boxShadow: '0 4px 16px rgba(15,23,42,0.04)' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '1.25rem', flexWrap: 'wrap', gap: '0.75rem' }}>
        <div>
          <h3 style={{ fontFamily: 'var(--font-heading)', fontSize: '1.15rem', fontWeight: '800', color: '#0f172a', display: 'flex', alignItems: 'center', gap: '0.5rem', margin: 0 }}>
            <ShieldCheck color="#059669" size={22} /> Designated Safe Shelters ({currentTaluka})
          </h3>
          <p style={{ fontSize: '0.8rem', color: '#64748b', margin: '0.25rem 0 0 0' }}>
            Elevated flood relief centers equipped with clean water, emergency rations, and first aid.
          </p>
        </div>
        {onOpenEvacuationRoute && (
          <button
            onClick={onOpenEvacuationRoute}
            style={{
              background: '#dc2626',
              color: '#ffffff',
              border: 'none',
              padding: '0.5rem 1rem',
              borderRadius: '6px',
              fontWeight: '700',
              fontSize: '0.8125rem',
              cursor: 'pointer',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '0.4rem',
              boxShadow: '0 2px 4px rgba(220,38,38,0.25)'
            }}
          >
            <Navigation size={14} /> Get Evacuation Guidance
          </button>
        )}
      </div>

      {filteredShelters.length === 0 ? (
        <div style={{ padding: '2.5rem 1rem', textAlign: 'center', background: '#f8fafc', borderRadius: '8px', border: '1.5px dashed #cbd5e1' }}>
          <ShieldCheck size={36} color="#94a3b8" style={{ margin: '0 auto 0.5rem auto' }} />
          <p style={{ fontSize: '0.92rem', fontWeight: '700', color: '#334155', margin: 0 }}>
            No active shelters currently registered for {currentTaluka}.
          </p>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.35rem', margin: 0 }}>
            Contact the Ratnagiri District Disaster Control Room at <strong>02352-222233</strong> or <strong>1077</strong> for safe high-ground locations.
          </p>
        </div>
      ) : (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '1rem' }}>
          {filteredShelters.map((shelter) => {
            const occPercent = Math.round((shelter.occupied_beds / shelter.total_capacity) * 100);
            const availableBeds = Math.max(0, shelter.total_capacity - shelter.occupied_beds);

            return (
              <div
                key={shelter.id}
                style={{
                  border: '1px solid #e2e8f0',
                  borderRadius: '10px',
                  padding: '1.15rem',
                  background: '#f8fafc',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: '0.65rem',
                  boxShadow: '0 1px 3px rgba(0,0,0,0.04)'
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '0.5rem' }}>
                  <h4 style={{ fontSize: '0.95rem', fontWeight: '700', color: '#0f172a', margin: 0 }}>
                    {shelter.name}
                  </h4>
                  {getStatusBadge(shelter.status)}
                </div>

                <div style={{ fontSize: '0.8rem', color: '#475569', display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
                  <MapPin size={14} color="#0284c7" />
                  <span style={{ flex: 1, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{shelter.address}</span>
                  <span style={{ fontSize: '0.72rem', fontWeight: '700', color: '#047857', background: '#d1fae5', padding: '0.15rem 0.4rem', borderRadius: '4px', whiteSpace: 'nowrap' }}>
                    {shelter.elevation_meters}m elevation
                  </span>
                </div>

                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.75rem', color: '#475569', marginBottom: '0.3rem' }}>
                    <span>Available: <strong style={{ color: availableBeds > 0 ? '#059669' : '#dc2626' }}>{availableBeds} beds free</strong></span>
                    <span>{shelter.occupied_beds} / {shelter.total_capacity} ({occPercent}%)</span>
                  </div>
                  <div style={{ width: '100%', height: '6px', background: '#e2e8f0', borderRadius: '3px', overflow: 'hidden' }}>
                    <div
                      style={{
                        width: `${Math.min(100, occPercent)}%`,
                        height: '100%',
                        background: occPercent > 90 ? '#dc2626' : occPercent > 60 ? '#f59e0b' : '#10b981',
                        borderRadius: '3px'
                      }}
                    />
                  </div>
                </div>

                <div style={{ display: 'flex', gap: '0.4rem', flexWrap: 'wrap' }}>
                  {shelter.has_medical && (
                    <span style={{ fontSize: '0.7rem', background: '#eff6ff', color: '#1d4ed8', border: '1px solid #bfdbfe', padding: '0.15rem 0.45rem', borderRadius: '4px', fontWeight: '600' }}>
                      🏥 Medical First Aid
                    </span>
                  )}
                  {shelter.has_food_water && (
                    <span style={{ fontSize: '0.7rem', background: '#f0fdf4', color: '#15803d', border: '1px solid #bbf7d0', padding: '0.15rem 0.45rem', borderRadius: '4px', fontWeight: '600' }}>
                      🍲 Clean Food & Water
                    </span>
                  )}
                  {shelter.has_power_backup && (
                    <span style={{ fontSize: '0.7rem', background: '#fffbeb', color: '#b45309', border: '1px solid #fde68a', padding: '0.15rem 0.45rem', borderRadius: '4px', fontWeight: '600' }}>
                      ⚡ Emergency Power
                    </span>
                  )}
                </div>

                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '0.35rem', paddingTop: '0.65rem', borderTop: '1px solid #e2e8f0', flexWrap: 'wrap', gap: '0.5rem' }}>
                  <span style={{ fontSize: '0.75rem', color: '#64748b' }}>
                    Contact: {shelter.contact || 'EOC Desk'}
                  </span>
                  <div style={{ display: 'flex', gap: '0.75rem', alignItems: 'center' }}>
                    <a
                      href={`https://www.google.com/maps/dir/?api=1&destination=${shelter.lat || shelter.latitude},${shelter.long || shelter.longitude}`}
                      target="_blank"
                      rel="noopener noreferrer"
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#15803d',
                        textDecoration: 'none',
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: '0.3rem',
                        padding: '0.25rem 0.5rem',
                        borderRadius: '4px',
                        background: '#f0fdf4'
                      }}
                    >
                      <Navigation size={13} /> Maps
                    </a>
                    <a
                      href={`tel:${shelter.contact || '1078'}`}
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#0284c7',
                        textDecoration: 'none',
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: '0.3rem',
                        padding: '0.25rem 0.5rem',
                        borderRadius: '4px',
                        background: '#f0f9ff'
                      }}
                    >
                      <Phone size={13} /> Call
                    </a>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};

