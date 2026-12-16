import React, { useState, useEffect } from 'react';
import { Camera, CheckCircle, Clock, AlertTriangle, Filter, Check, X, ShieldAlert, RefreshCw, Sliders } from 'lucide-react';
import {
  fetchDamagePhotos,
  verifyDamagePhoto,
  verifyIncidentWorkflow,
  fetchClassificationRules,
  upsertClassificationRule
} from '../../../services/api';
import { useAuthority } from '../../../context/AuthorityContext';

export const DamagePhotoAudit = ({ talukas = [] }) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();
  const [photos, setPhotos] = useState([]);
  const [selectedTaluka, setSelectedTaluka] = useState(isTalukaAuthority() ? currentAuthority.talukaId : 'all');
  const [statusFilter, setStatusFilter] = useState('all');
  const [processingId, setProcessingId] = useState(null);
  const [showRulesModal, setShowRulesModal] = useState(false);
  const [rules, setRules] = useState([]);
  const [savingRule, setSavingRule] = useState(false);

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

  const handleOpenRules = async () => {
    setShowRulesModal(true);
    try {
      const list = await fetchClassificationRules();
      setRules(list);
    } catch (err) {
      console.warn('Classification rules fetch failed:', err);
    }
  };

  const handleToggleRuleVisibility = async (rule) => {
    setSavingRule(true);
    try {
      const nextInstant = !rule.public_map_visible;
      await upsertClassificationRule({
        ...rule,
        public_map_visible: nextInstant,
        initial_status: nextInstant ? 'community_reported' : 'pending_verification',
        notify_authority_immediately: nextInstant,
        role: isDistrictAuthority() ? 'DISTRICT_AUTHORITY' : 'TALUKA_AUTHORITY',
        updated_by: currentAuthority.name
      });
      const refreshed = await fetchClassificationRules();
      setRules(refreshed);
    } catch (err) {
      console.error('Update classification rule error:', err);
    } finally {
      setSavingRule(false);
    }
  };

  const handleWorkflowAction = async (itemId, action, severity, notes = '') => {
    setProcessingId(itemId);
    const role = isDistrictAuthority() ? 'DISTRICT_AUTHORITY' : 'TALUKA_AUTHORITY';
    try {
      await verifyIncidentWorkflow(itemId, action, severity, notes, currentAuthority.name, role);
      loadPhotos();
    } catch {
      try {
        const legacyStatus = action === 'reject' ? 'rejected' : action === 'resolve' ? 'resolved' : 'verified';
        await verifyDamagePhoto(itemId, legacyStatus, severity, notes, currentAuthority.name);
        loadPhotos();
      } catch (err) {
        console.error('Verify incident error:', err);
      }
    } finally {
      setProcessingId(null);
    }
  };

  const criticalUnverifiedCount = photos.filter((p) => (p.status || '').toLowerCase() === 'community_reported').length;
  const pendingReviewCount = photos.filter((p) => ['pending_verification', 'pending_review'].includes((p.status || '').toLowerCase())).length;
  const staleCount = photos.filter((p) => Boolean(p.is_stale)).length;

  const filteredPhotos = photos.filter((item) => {
    const st = (item.status || 'pending_review').toLowerCase();
    if (statusFilter === 'community_reported') return st === 'community_reported';
    if (statusFilter === 'pending_verification') return st === 'pending_verification' || st === 'pending_review';
    if (statusFilter === 'stale') return Boolean(item.is_stale);
    if (statusFilter === 'verified') return st === 'verified' || st === 'in_progress';
    if (statusFilter === 'resolved') return st === 'resolved';
    return true;
  });

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem' }}>
        <div>
          <h2 className="auth-panel-title">
            <Camera color="#f59e0b" size={22} />
            Risk-Based Incident Audit & Ground Truth Verification
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            {isDistrictAuthority()
              ? 'Audit live unverified community disaster reports alongside general infrastructure submissions awaiting pre-publication approval.'
              : `Incident reports logged within ${currentAuthority.jurisdiction || 'your Taluka'}.`}
          </p>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
          <button
            onClick={handleOpenRules}
            style={{ background: '#0f172a', color: '#ffffff', border: 'none', padding: '0.45rem 0.75rem', borderRadius: '6px', fontSize: '0.78rem', fontWeight: '700', cursor: 'pointer', display: 'inline-flex', alignItems: 'center', gap: '0.35rem' }}
          >
            <Sliders size={14} /> Classification Rules
          </button>

          {isDistrictAuthority() && (
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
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
      </div>

      <div style={{ display: 'flex', gap: '0.5rem', flexWrap: 'wrap', marginTop: '0.75rem' }}>
        {[
          { key: 'all', label: `All (${photos.length})` },
          { key: 'community_reported', label: `Critical Unverified (${criticalUnverifiedCount})` },
          { key: 'pending_verification', label: `Pending Approval (${pendingReviewCount})` },
          { key: 'stale', label: `Stale / Revalidate (${staleCount})` },
          { key: 'verified', label: 'Verified / Active' },
          { key: 'resolved', label: 'Resolved' }
        ].map((tab) => (
          <button
            key={tab.key}
            onClick={() => setStatusFilter(tab.key)}
            style={{
              background: statusFilter === tab.key ? '#0284c7' : '#f1f5f9',
              color: statusFilter === tab.key ? '#ffffff' : '#334155',
              border: '1px solid #cbd5e1',
              borderRadius: '999px',
              padding: '0.32rem 0.75rem',
              fontSize: '0.75rem',
              fontWeight: '700',
              cursor: 'pointer'
            }}
          >
            {tab.label}
          </button>
        ))}
      </div>

      {showRulesModal && (
        <div style={{ marginTop: '1rem', background: '#f8fafc', border: '1.5px solid #0f172a', borderRadius: '8px', padding: '1rem' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.6rem' }}>
            <div>
              <strong style={{ fontSize: '0.92rem', color: '#0f172a' }}>Backend Risk Classification Rules (Admin Configurable)</strong>
              <p style={{ margin: '0.15rem 0 0 0', fontSize: '0.75rem', color: '#475569' }}>
                Toggle whether matching category + minimum severity publishes immediately on Citizen Map (`community_reported`) or requires Authority pre-approval (`pending_verification`).
              </p>
            </div>
            <button
              onClick={() => setShowRulesModal(false)}
              style={{ background: '#e2e8f0', border: 'none', borderRadius: '4px', padding: '0.3rem 0.6rem', fontWeight: '700', cursor: 'pointer' }}
            >
              Close
            </button>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(290px, 1fr))', gap: '0.5rem', maxHeight: '260px', overflowY: 'auto' }}>
            {rules.map((r) => (
              <div key={r.rule_key} style={{ background: '#ffffff', border: '1px solid #cbd5e1', borderRadius: '6px', padding: '0.6rem', display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '0.5rem' }}>
                <div style={{ fontSize: '0.75rem' }}>
                  <div style={{ fontWeight: '800', color: '#0f172a' }}>{r.category_pattern} ({r.min_severity}+)</div>
                  <div style={{ color: '#64748b' }}>{r.risk_classification} • {r.public_map_visible ? 'Instant Public Map' : 'Authority Gate'}</div>
                </div>
                <button
                  disabled={savingRule}
                  onClick={() => handleToggleRuleVisibility(r)}
                  style={{
                    background: r.public_map_visible ? '#f97316' : '#64748b',
                    color: '#ffffff',
                    border: 'none',
                    borderRadius: '4px',
                    padding: '0.28rem 0.55rem',
                    fontSize: '0.7rem',
                    fontWeight: '800',
                    cursor: 'pointer'
                  }}
                >
                  {r.public_map_visible ? 'Instant ON' : 'Gate ON'}
                </button>
              </div>
            ))}
          </div>
        </div>
      )}

      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))', gap: '1.25rem', marginTop: '1rem' }}>
        {filteredPhotos.length === 0 ? (
          <div style={{ gridColumn: '1 / -1', padding: '2.5rem', textAlign: 'center', background: '#f8fafc', borderRadius: '8px', border: '1.5px dashed #cbd5e1' }}>
            <Camera size={36} color="#94a3b8" style={{ margin: '0 auto 0.5rem auto' }} />
            <p style={{ fontWeight: '700', color: '#475569' }}>No incident reports match the selected filter.</p>
          </div>
        ) : (
          filteredPhotos.map((item) => {
            const st = (item.status || 'pending_review').toLowerCase();
            const isCommunityUnverified = st === 'community_reported' || st === 'unverified';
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
              : isCommunityUnverified
              ? 'CRITICAL • UNVERIFIED'
              : 'PENDING VERIFICATION';
            const statusColor = isResolved || isVerified
              ? '#16a34a'
              : isRejected
              ? '#dc2626'
              : isCommunityUnverified
              ? '#ea580c'
              : isInProgress
              ? '#0284c7'
              : '#475569';

            return (
              <div key={item.id} style={{ background: '#ffffff', border: isCommunityUnverified ? '2px solid #fb923c' : '1.5px solid #cbd5e1', borderRadius: '8px', overflow: 'hidden', display: 'flex', flexDirection: 'column', boxShadow: '0 2px 4px rgba(0,0,0,0.03)' }}>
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
                  <div style={{ width: '100%', height: '120px', background: '#f8fafc', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#94a3b8', fontSize: '0.78rem', fontWeight: '700' }}>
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

                  <div style={{ display: 'flex', gap: '0.35rem', flexWrap: 'wrap' }}>
                    {item.is_stale && (
                      <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#fef3c7', color: '#92400e', padding: '2px 6px', borderRadius: '4px' }}>
                        🕒 STALE • NEEDS REVALIDATION
                      </span>
                    )}
                    {item.official_warning && (
                      <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#fee2e2', color: '#991b1b', padding: '2px 6px', borderRadius: '4px' }}>
                        🚨 OFFICIAL WARNING ESCALATED
                      </span>
                    )}
                    {item.duplicate_of_id && (
                      <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#e0f2fe', color: '#0369a1', padding: '2px 6px', borderRadius: '4px' }}>
                        NEARBY DUPLICATE FLAG
                      </span>
                    )}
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
                    <div>Community signals: 👍 <strong>{item.confirm_count || 0}</strong> • 📈 <strong>{item.worsened_count || 0}</strong> • ⚑ <strong>{item.inaccurate_count || 0}</strong></div>
                    <div>Submitted by: <span style={{ color: '#334155' }}>{item.submitted_by}</span></div>
                    <div>Logged: {new Date(item.timestamp).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' })}</div>
                    {item.auditRemarks && (
                      <div style={{ color: '#0284c7', fontWeight: '700', marginTop: '0.2rem' }}>
                        Remarks: {item.auditRemarks}
                      </div>
                    )}
                  </div>

                  <div style={{ marginTop: '0.75rem', paddingTop: '0.6rem', borderTop: '1px solid #e2e8f0', display: 'flex', flexWrap: 'wrap', gap: '0.4rem', justifyContent: 'flex-end' }}>
                    {(isCommunityUnverified || st === 'pending_verification' || st === 'pending_review') && (
                      <button
                        onClick={() => handleWorkflowAction(item.id, 'verify', item.severity, 'Verified & Approved by Authority Officer')}
                        disabled={processingId === item.id}
                        style={{ background: '#10b981', border: 'none', color: '#ffffff', padding: '0.35rem 0.75rem', borderRadius: '4px', fontSize: '0.74rem', fontWeight: '800', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.25rem' }}
                      >
                        <Check size={12} /> Verify & Approve
                      </button>
                    )}
                    {(isCommunityUnverified || isVerified) && !item.official_warning && (
                      <button
                        onClick={() => handleWorkflowAction(item.id, 'escalate', 'Critical', 'Escalated to official disaster warning')}
                        disabled={processingId === item.id}
                        style={{ background: '#dc2626', border: 'none', color: '#ffffff', padding: '0.35rem 0.75rem', borderRadius: '4px', fontSize: '0.74rem', fontWeight: '800', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.25rem' }}
                      >
                        <ShieldAlert size={12} /> Escalate Warning
                      </button>
                    )}
                    {item.is_stale && (
                      <button
                        onClick={() => handleWorkflowAction(item.id, 'revalidate', item.severity, 'Revalidated as currently active hazard')}
                        disabled={processingId === item.id}
                        style={{ background: '#f59e0b', border: 'none', color: '#ffffff', padding: '0.35rem 0.7rem', borderRadius: '4px', fontSize: '0.74rem', fontWeight: '800', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.25rem' }}
                      >
                        <RefreshCw size={12} /> Revalidate
                      </button>
                    )}
                    {!isResolved && !isRejected && (
                      <>
                        <button
                          onClick={() => handleWorkflowAction(item.id, 'reject', item.severity, 'Rejected by Duty Officer')}
                          disabled={processingId === item.id}
                          style={{ background: '#f1f5f9', border: '1px solid #cbd5e1', color: '#64748b', padding: '0.35rem 0.7rem', borderRadius: '4px', fontSize: '0.74rem', cursor: 'pointer', fontWeight: '600' }}
                        >
                          <X size={12} /> Reject
                        </button>
                        <button
                          onClick={() => handleWorkflowAction(item.id, 'resolve', item.severity, 'Incident resolved on ground')}
                          disabled={processingId === item.id}
                          style={{ background: '#0284c7', border: 'none', color: '#ffffff', padding: '0.35rem 0.7rem', borderRadius: '4px', fontSize: '0.74rem', fontWeight: '800', cursor: 'pointer' }}
                        >
                          Mark Resolved
                        </button>
                      </>
                    )}
                    {(isResolved || isRejected) && (
                      <span style={{ fontSize: '0.72rem', color: statusColor, fontFamily: 'var(--font-mono)', fontWeight: '700' }}>
                        {isResolved ? '✓ Resolved by: ' : '✕ Audited by: '}{item.verified_by || 'Disaster Cell'}
                      </span>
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
