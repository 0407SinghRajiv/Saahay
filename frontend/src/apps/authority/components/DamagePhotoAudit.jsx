import React, { useState, useEffect } from 'react';
import { Camera, CheckCircle, Clock, AlertTriangle, Filter, Check, X, MessageSquare } from 'lucide-react';
import { fetchDamagePhotos, verifyDamagePhoto } from '../../../services/api';
import { useAuthority } from '../../../context/AuthorityContext';

export const DamagePhotoAudit = ({ talukas = [] }) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();
  const [photos, setPhotos] = useState([]);
  const [selectedTaluka, setSelectedTaluka] = useState(isTalukaAuthority() ? currentAuthority.talukaId : 'all');
  const [processingId, setProcessingId] = useState(null);

  useEffect(() => {
    if (isTalukaAuthority()) {
      setSelectedTaluka(currentAuthority.talukaId);
    }
  }, [isTalukaAuthority, currentAuthority]);

  const loadPhotos = async () => {
    const filter = isTalukaAuthority() ? currentAuthority.talukaId : (selectedTaluka === 'all' ? '' : selectedTaluka);
    const data = await fetchDamagePhotos(filter);
    setPhotos(data);
  };

  useEffect(() => {
    loadPhotos();
  }, [selectedTaluka, currentAuthority]);

  const handleVerify = async (photoId, status, severity, notes = '') => {
    setProcessingId(photoId);
    try {
      await verifyDamagePhoto(photoId, status, severity, notes, currentAuthority.name);
      loadPhotos();
    } catch (err) {
      console.error('Verify photo error:', err);
    } finally {
      setProcessingId(null);
    }
  };

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem' }}>
        <div>
          <h2 className="auth-panel-title">
            <Camera color="#f59e0b" size={22} />
            Damage Photo Gallery & Ground Truth Audit
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            {isDistrictAuthority()
              ? 'District-wide audit of geotagged damage reports submitted by citizens and emergency field inspectors.'
              : `Damage reports logged within ${currentAuthority.jurisdiction || 'your Taluka'}.`}
          </p>
        </div>

        {isDistrictAuthority() && (
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
            <Filter size={15} color="#475569" />
            <select
              value={selectedTaluka}
              onChange={(e) => setSelectedTaluka(e.target.value)}
              style={{ background: '#ffffff', border: '1.5px solid #0f172a', color: '#0f172a', padding: '0.4rem 0.6rem', borderRadius: '6px', fontSize: '0.8rem', fontWeight: '700' }}
            >
              <option value="all">All Talukas (District View)</option>
              {talukas.map((t) => (
                <option key={t.id || t.name} value={t.id || t.name}>{t.name}</option>
              ))}
            </select>
          </div>
        )}
      </div>

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '1.25rem', marginTop: '1rem' }}>
        {photos.length === 0 ? (
          <div style={{ gridColumn: '1 / -1', padding: '2.5rem', textAlign: 'center', background: '#f8fafc', borderRadius: '8px', border: '1.5px dashed #cbd5e1' }}>
            <Camera size={36} color="#94a3b8" style={{ margin: '0 auto 0.5rem auto' }} />
            <p style={{ fontWeight: '700', color: '#475569' }}>No damage photo submissions found for this jurisdiction.</p>
          </div>
        ) : (
          photos.map((item) => {
            const st = (item.status || 'pending_review').toLowerCase();
            const isVerified = st === 'verified';
            const isResolved = st === 'resolved';
            const isInProgress = st === 'in_progress';
            const isRejected = st === 'rejected';
            const statusLabel = isResolved
              ? 'RESOLVED'
              : isInProgress
              ? 'IN PROGRESS'
              : isVerified
              ? 'VERIFIED'
              : isRejected
              ? 'REJECTED'
              : 'PENDING REVIEW';
            const statusColor = isResolved || isVerified
              ? '#16a34a'
              : isRejected
              ? '#dc2626'
              : isInProgress
              ? '#0284c7'
              : '#d97706';

            return (
              <div key={item.id} style={{ background: '#ffffff', border: '1.5px solid #cbd5e1', borderRadius: '8px', overflow: 'hidden', display: 'flex', flexDirection: 'column', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
                {item.photo_url ? (
                  <img
                    src={item.photo_url}
                    alt={item.title}
                    style={{ width: '100%', height: '180px', objectFit: 'cover' }}
                    onError={(e) => {
                      e.target.src = 'https://images.unsplash.com/photo-1547683905-f686c993aae5?w=600&q=80';
                    }}
                  />
                ) : (
                  <div style={{ width: '100%', height: '140px', background: '#f8fafc', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#94a3b8', fontSize: '0.78rem', fontWeight: '700' }}>
                    No Photo Attached
                  </div>
                )}

                <div style={{ padding: '1rem', display: 'flex', flexDirection: 'column', flex: 1, gap: '0.4rem' }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap' }}>
                    <span style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', fontWeight: '800', background: item.severity === 'Severe' || item.severity === 'Critical' || item.severity === 'High' ? '#fee2e2' : '#fef3c7', color: item.severity === 'Severe' || item.severity === 'Critical' || item.severity === 'High' ? '#dc2626' : '#d97706', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                      {item.category ? `${item.category.toUpperCase()} • ` : ''}{item.severity?.toUpperCase()}
                    </span>

                    <span style={{ fontSize: '0.72rem', color: statusColor, fontWeight: '800', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
                      {isVerified || isResolved ? <CheckCircle size={13} /> : isRejected ? <X size={13} /> : <Clock size={13} />}
                      {statusLabel}
                    </span>
                  </div>

                  {item.reference_id && (
                    <div style={{ fontSize: '0.68rem', fontFamily: 'var(--font-mono)', color: '#64748b', fontWeight: '700' }}>
                      Ref: {item.reference_id}
                    </div>
                  )}

                  <h4 style={{ fontSize: '0.98rem', fontWeight: '800', color: '#0f172a', marginTop: '0.1rem' }}>
                    {item.title}
                  </h4>

                  <p style={{ fontSize: '0.78rem', color: '#475569', lineHeight: '1.4' }}>
                    {item.description}
                  </p>

                  <div style={{ fontSize: '0.72rem', color: '#64748b', marginTop: '0.3rem' }}>
                    <div>Taluka: <strong style={{ color: '#0f172a' }}>{item.taluka}</strong>{item.location ? ` • ${item.location}` : ''}</div>
                    {item.lat != null && item.long != null && (
                      <div>
                        GPS: <span style={{ fontFamily: 'monospace' }}>{Number(item.lat).toFixed(5)}, {Number(item.long).toFixed(5)}</span>
                        {item.is_geo_verified ? ' ✓ Geo-Verified' : ''}
                      </div>
                    )}
                    <div>Submitted by: <span style={{ color: '#334155' }}>{item.submitted_by}</span></div>
                    <div>Logged: {new Date(item.timestamp).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' })}</div>
                    {item.auditRemarks && (
                      <div style={{ color: '#0284c7', fontWeight: '700', marginTop: '0.2rem' }}>
                        Remarks: {item.auditRemarks}
                      </div>
                    )}
                  </div>

                  <div style={{ marginTop: '0.75rem', paddingTop: '0.6rem', borderTop: '1px solid #e2e8f0', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
                    {isResolved || isRejected ? (
                      <span style={{ fontSize: '0.72rem', color: statusColor, fontFamily: 'var(--font-mono)', fontWeight: '700' }}>
                        {isResolved ? '✓ Resolved by: ' : '✕ Audited by: '}{item.verified_by || 'Disaster Cell'}
                      </span>
                    ) : isVerified || isInProgress ? (
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', width: '100%', gap: '0.4rem' }}>
                        <span style={{ fontSize: '0.72rem', color: '#16a34a', fontFamily: 'var(--font-mono)', fontWeight: '700' }}>
                          ✓ Audited by: {item.verified_by || 'Disaster Cell'}
                        </span>
                        <button
                          onClick={() => handleVerify(item.id, 'resolved', item.severity, 'Incident resolved by field response unit')}
                          disabled={processingId === item.id}
                          style={{ background: '#0284c7', border: 'none', color: '#ffffff', padding: '0.35rem 0.75rem', borderRadius: '4px', fontSize: '0.72rem', fontWeight: '800', cursor: 'pointer' }}
                        >
                          Mark Resolved
                        </button>
                      </div>
                    ) : (
                      <div style={{ display: 'flex', gap: '0.4rem', width: '100%', justifyContent: 'flex-end' }}>
                        <button
                          onClick={() => handleVerify(item.id, 'rejected', item.severity, 'Rejected by Duty Officer')}
                          disabled={processingId === item.id}
                          style={{ background: '#f1f5f9', border: '1px solid #cbd5e1', color: '#64748b', padding: '0.35rem 0.7rem', borderRadius: '4px', fontSize: '0.75rem', cursor: 'pointer', fontWeight: '600' }}
                        >
                          <X size={12} /> Reject
                        </button>
                        <button
                          onClick={() => handleVerify(item.id, 'verified', item.severity, 'Verified & Approved for Relief Audit')}
                          disabled={processingId === item.id}
                          style={{ background: '#10b981', border: 'none', color: '#ffffff', padding: '0.35rem 0.85rem', borderRadius: '4px', fontSize: '0.75rem', fontWeight: '800', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.3rem' }}
                        >
                          <Check size={12} /> Verify & Approve
                        </button>
                      </div>
                    )}
                  </div>
                </div>
              </div>
            );
          })
        )}
      </div>
    </div>
  );
};
