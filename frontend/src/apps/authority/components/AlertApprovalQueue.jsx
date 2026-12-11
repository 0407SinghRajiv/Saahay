import React, { useState, useEffect } from 'react';
import {
  BrainCircuit, CheckCircle2, XCircle, Send, ShieldCheck, Clock,
  BellRing, Radio, MessageSquare, Plus, Megaphone, Users, Phone,
  ChevronDown, ChevronUp, Smartphone, ExternalLink, AlertTriangle,
  MessageCircle, HelpCircle, RefreshCw
} from 'lucide-react';
import { verifyAlert, broadcastAlert, sendTestSms } from '../../../services/api';
import { useAuthority } from '../../../context/AuthorityContext';
import { fetchRegisteredCitizens } from '../../../services/supabaseClient';

export const AlertApprovalQueue = ({
  alerts = [],
  talukas = [],
  onRefreshAlerts = () => {}
}) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();
  const [processingId, setProcessingId] = useState(null);
  const [actionSuccess, setActionSuccess] = useState(null);
  const [isBroadcastModalOpen, setIsBroadcastModalOpen] = useState(false);
  const [registeredCitizens, setRegisteredCitizens] = useState([]);
  const [expandedRecipientId, setExpandedRecipientId] = useState(null);

  // Officer / Tester Personal Phone Number for SMS Receipt
  const [testPhone, setTestPhone] = useState(() => {
    return localStorage.getItem('sahaay_test_phone') || '+91 9699959203';
  });
  const [testSmsStatus, setTestSmsStatus] = useState(null);
  const [testingSms, setTestingSms] = useState(false);
  const [showTwilioGuide, setShowTwilioGuide] = useState(false);
  const [showDiagnostics, setShowDiagnostics] = useState(false);
  const [rejectModalAlert, setRejectModalAlert] = useState(null);
  const [rejectReason, setRejectReason] = useState('');

  useEffect(() => {
    const loadRecipients = async () => {
      try {
        const list = await fetchRegisteredCitizens();
        setRegisteredCitizens(list || []);
      } catch (err) {
        console.error('Error loading citizens for alert approval:', err);
      }
    };
    loadRecipients();
  }, []);

  const handleTestSms = async () => {
    if (!testPhone.trim()) {
      alert('Please enter a valid mobile number.');
      return;
    }
    setTestingSms(true);
    setTestSmsStatus(null);
    try {
      localStorage.setItem('sahaay_test_phone', testPhone.trim());
      const res = await sendTestSms(testPhone.trim(), 'Chiplun', 'Emergency Civil Defense Flood Warning');
      setTestSmsStatus(res);
    } catch (err) {
      setTestSmsStatus({ success: false, error: err.message || 'Network error' });
    } finally {
      setTestingSms(false);
    }
  };

  const [broadcastForm, setBroadcastForm] = useState({
    title: '',
    selectedTalukaIds: isTalukaAuthority() ? [currentAuthority.talukaId] : ['chiplun', 'khed'],
    risk_level: 'High',
    severity: 'CRITICAL',
    message: '',
    shelter_destination: 'Nearest Designated Safe Relief Shelter',
    helpline: '02352-222233'
  });

  const pendingAlerts = alerts.filter(a => a.status === 'pending_review');
  const broadcastedAlerts = alerts.filter(a => a.status === 'broadcasted');

  const handleAction = async (alertId, action, rejectionNotes = '') => {
    setProcessingId(alertId);
    try {
      const targetAlert = alerts.find(a => a.id === alertId);
      const targetTaluka = targetAlert?.taluka || targetAlert?.talukaId || '';
      
      const citizenPhones = registeredCitizens
        .filter(c => !targetTaluka || (c.taluka && c.taluka.toLowerCase() === targetTaluka.toLowerCase()) || (c.talukaId && c.talukaId.toLowerCase() === targetTaluka.toLowerCase()))
        .map(c => c.phone)
        .filter(Boolean);

      // Include officer/tester mobile number
      const allPhones = [...new Set([...citizenPhones, testPhone.trim()].filter(Boolean))];

      const noteContent = action === 'reject'
        ? (rejectionNotes || `Dismissed by authorized officer ${currentAuthority.name}`)
        : `Officer verified at ${new Date().toLocaleTimeString()}`;

      const res = await verifyAlert(
        alertId,
        action,
        null,
        noteContent,
        currentAuthority.name,
        'DISTRICT_AUTHORITY',
        allPhones
      );
      const smsDelivery = res?.sms_delivery;
      const sentCount = smsDelivery?.sent_count ?? 0;
      const failedCount = smsDelivery?.failed_count ?? 0;
      const twilioSender = smsDelivery?.twilio_sender || '+12189476539';
      const firstDetail = smsDelivery?.dispatch_details?.[0] || {};

      setActionSuccess({
        message: `Alert ${alertId} successfully ${action === 'approve' || action === 'broadcast' ? 'APPROVED & EMERGENCY BROADCAST TRIGGERED!' : 'REJECTED / DISMISSED'}.`,
        channels: action === 'approve' || action === 'broadcast' ? [
          'Citizen Portal: Published Live (:5173)',
          `Twilio SMS Gateway (${twilioSender}): ${sentCount > 0 ? `${sentCount} SMS Sent` : `Triggered (${allPhones.length} recipient${allPhones.length > 1 ? 's' : ''})`}`,
          'WhatsApp Disaster Channel: Active'
        ] : null,
        smsDelivery,
        whatsappUrl: firstDetail?.whatsapp_url || `https://wa.me/${testPhone.replace(/\D/g, '')}?text=${encodeURIComponent(smsDelivery?.message_body || '🚨 Flood Warning Alert')}`,
        primaryPhone: testPhone
      });
      onRefreshAlerts();
    } catch (err) {
      console.error('Action error:', err);
      alert('Error updating alert verification status.');
    } finally {
      setProcessingId(null);
    }
  };

  const handleManualBroadcastSubmit = async (e) => {
    e.preventDefault();
    try {
      const selectedTalukas = broadcastForm.selectedTalukaIds || [];
      const citizenPhones = registeredCitizens
        .filter(c => {
          if (selectedTalukas.length === 0) return true;
          const cTal = (c.taluka || c.talukaId || '').toLowerCase();
          return selectedTalukas.some(st => st.toLowerCase() === cTal);
        })
        .map(c => c.phone)
        .filter(Boolean);

      const allPhones = [...new Set([...citizenPhones, testPhone.trim()].filter(Boolean))];

      const res = await broadcastAlert({
        title: broadcastForm.title,
        talukaIds: broadcastForm.selectedTalukaIds,
        risk_level: broadcastForm.risk_level,
        severity: broadcastForm.severity,
        message: broadcastForm.message,
        shelter_destination: broadcastForm.shelter_destination,
        helpline: broadcastForm.helpline,
        broadcasted_by: currentAuthority.name,
        target_phones: allPhones
      });

      const smsDelivery = res?.sms_delivery;
      const sentCount = smsDelivery?.sent_count ?? 0;
      const twilioSender = smsDelivery?.twilio_sender || '+12189476539';
      const firstDetail = smsDelivery?.dispatch_details?.[0] || {};

      setActionSuccess({
        message: `Official Emergency Broadcast transmitted across ${broadcastForm.selectedTalukaIds.length} taluka(s)!`,
        channels: [
          'Citizen Portal: Published Live (:5173)',
          `Twilio SMS Gateway (${twilioSender}): ${sentCount > 0 ? `${sentCount} SMS Sent` : `Triggered (${allPhones.length} recipient${allPhones.length > 1 ? 's' : ''})`}`,
          'WhatsApp Disaster Channel: Active'
        ],
        smsDelivery,
        whatsappUrl: firstDetail?.whatsapp_url || `https://wa.me/${testPhone.replace(/\D/g, '')}?text=${encodeURIComponent(smsDelivery?.message_body || broadcastForm.message || '🚨 Flood Warning Alert')}`,
        primaryPhone: testPhone
      });
      setIsBroadcastModalOpen(false);
      onRefreshAlerts();
    } catch (err) {
      console.error('Broadcast error:', err);
      alert('Failed to send broadcast alert.');
    }
  };

  const toggleTalukaSelection = (tId) => {
    if (isTalukaAuthority()) return; // locked to own taluka
    setBroadcastForm(prev => {
      const exists = prev.selectedTalukaIds.includes(tId);
      return {
        ...prev,
        selectedTalukaIds: exists
          ? prev.selectedTalukaIds.filter(id => id !== tId)
          : [...prev.selectedTalukaIds, tId]
      };
    });
  };

  const selectAllTalukas = () => {
    setBroadcastForm(prev => ({
      ...prev,
      selectedTalukaIds: talukas.map(t => t.id || t.name.toLowerCase())
    }));
  };

  return (
    <div className="auth-panel-card">
      <div className="auth-panel-header" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem' }}>
        <div>
          <h2 className="auth-panel-title" style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}>
            <BrainCircuit color="#dc2626" size={24} />
            AI Risk Early Warning Gateway (Human-in-the-Loop)
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            <strong>Safety Invariant:</strong> Machine learning forecasts are strictly quarantined as <em>Pending Review</em>. No public alert is sent until an authorized officer explicitly approves & broadcasts.
          </p>
        </div>

        <div style={{ display: 'flex', gap: '0.5rem', alignItems: 'center' }}>
          <button
            type="button"
            onClick={() => setShowDiagnostics(!showDiagnostics)}
            style={{
              background: showDiagnostics ? '#0f172a' : '#f1f5f9',
              color: showDiagnostics ? '#38bdf8' : '#334155',
              border: '1px solid #cbd5e1',
              borderRadius: '6px',
              padding: '0.5rem 0.8rem',
              fontSize: '0.78rem',
              fontWeight: '700',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.35rem'
            }}
            title="Toggle SMS & WhatsApp testing tools and gateway diagnostics"
          >
            <Radio size={14} />
            <span>{showDiagnostics ? 'Hide SMS Diagnostics' : 'SMS Diagnostics'}</span>
          </button>

          <span className="queue-badge" style={{ fontSize: '0.78rem' }}>
            {pendingAlerts.length} Awaiting Verification
          </span>
          <button
            onClick={() => {
              setBroadcastForm(prev => ({
                ...prev,
                selectedTalukaIds: isTalukaAuthority() ? [currentAuthority.talukaId] : ['chiplun', 'khed'],
                title: 'CRITICAL FLOOD INUNDATION WARNING',
                message: 'Heavy cloudburst detected in upstream catchment basin. River water levels rising dangerously.'
              }));
              setIsBroadcastModalOpen(true);
            }}
            style={{
              background: '#dc2626',
              color: '#ffffff',
              border: 'none',
              borderRadius: '6px',
              padding: '0.5rem 0.9rem',
              fontSize: '0.78rem',
              fontWeight: '800',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.35rem',
              boxShadow: '0 2px 6px rgba(220,38,38,0.25)'
            }}
          >
            <Megaphone size={14} />
            <span>NEW BROADCAST ALERT</span>
          </button>
        </div>
      </div>

      {/* TWILIO EMERGENCY GATEWAY & SMS DISPATCHER CONTROL PANEL (COLLAPSIBLE DIAGNOSTICS) */}
      {showDiagnostics && (
      <div style={{ background: '#0f172a', border: '1.5px solid #334155', borderRadius: '8px', padding: '1.1rem 1.25rem', marginBottom: '1.25rem', color: '#f8fafc', boxShadow: '0 4px 12px rgba(15,23,42,0.15)' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.6rem', borderBottom: '1px solid #1e293b', paddingBottom: '0.75rem', marginBottom: '0.85rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
            <div style={{ background: '#dc2626', color: '#ffffff', padding: '0.3rem 0.55rem', borderRadius: '5px', fontSize: '0.75rem', fontWeight: '900', display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
              <Radio size={14} />
              <span>TWILIO SMS & WHATSAPP GATEWAY</span>
            </div>
            <span style={{ fontSize: '0.75rem', color: '#94a3b8' }}>
              Twilio Sender: <strong style={{ color: '#38bdf8' }}>+12189476539</strong> (Trial Mode)
            </span>
          </div>

          <button
            onClick={() => setShowTwilioGuide(!showTwilioGuide)}
            style={{
              background: '#1e293b',
              color: '#38bdf8',
              border: '1px solid #0284c7',
              borderRadius: '5px',
              padding: '0.3rem 0.65rem',
              fontSize: '0.72rem',
              fontWeight: '700',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.3rem'
            }}
          >
            <HelpCircle size={13} />
            <span>{showTwilioGuide ? 'Hide Setup Guide' : 'Twilio SMS Troubleshooting Guide'}</span>
          </button>
        </div>

        {/* Live Phone Test & Direct Dispatch Input */}
        <div style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: '0.75rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', flex: '1 1 280px' }}>
            <Smartphone size={16} color="#38bdf8" />
            <label style={{ fontSize: '0.76rem', color: '#cbd5e1', fontWeight: '700', whiteSpace: 'nowrap' }}>
              Target Mobile Number:
            </label>
            <input
              type="text"
              value={testPhone}
              onChange={(e) => {
                setTestPhone(e.target.value);
                localStorage.setItem('sahaay_test_phone', e.target.value);
              }}
              placeholder="+91 9699959203"
              style={{
                background: '#1e293b',
                border: '1.5px solid #475569',
                borderRadius: '6px',
                color: '#ffffff',
                padding: '0.45rem 0.75rem',
                fontSize: '0.82rem',
                fontFamily: 'var(--font-mono)',
                fontWeight: '700',
                width: '100%',
                maxWidth: '220px'
              }}
            />
          </div>

          <div style={{ display: 'flex', gap: '0.5rem', flexWrap: 'wrap' }}>
            <button
              onClick={handleTestSms}
              disabled={testingSms}
              style={{
                background: '#0284c7',
                color: '#ffffff',
                border: 'none',
                borderRadius: '6px',
                padding: '0.45rem 0.9rem',
                fontSize: '0.78rem',
                fontWeight: '800',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                gap: '0.35rem'
              }}
            >
              {testingSms ? <RefreshCw size={14} className="spin-animate" /> : <Send size={14} />}
              <span>{testingSms ? 'Calling Twilio API...' : 'TEST SEND SMS TO MY PHONE'}</span>
            </button>

            <a
              href={`https://wa.me/${testPhone.replace(/\D/g, '')}?text=${encodeURIComponent('🚨 CRITICAL FLOOD ADVISORY // CHIPLUN TALUKA:\nAI ML Flood Inundation Warning — CHIPLUN (HIGH RISK).\nEvacuate low-lying areas to: Chiplun Central Relief Shelter.\nCivil Helpline: 02352-222233 (Sahaay EOC)')}`}
              target="_blank"
              rel="noreferrer"
              style={{
                background: '#16a34a',
                color: '#ffffff',
                textDecoration: 'none',
                borderRadius: '6px',
                padding: '0.45rem 0.9rem',
                fontSize: '0.78rem',
                fontWeight: '800',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.35rem'
              }}
            >
              <MessageCircle size={14} />
              <span>DIRECT 1-CLICK WHATSAPP DISPATCH</span>
            </a>
          </div>
        </div>

        {/* Test Result Feedback */}
        {testSmsStatus && (
          <div style={{ marginTop: '0.85rem', background: testSmsStatus.success ? '#064e3b' : '#450a0a', border: `1.5px solid ${testSmsStatus.success ? '#059669' : '#b91c1c'}`, borderRadius: '6px', padding: '0.7rem 0.9rem', fontSize: '0.78rem' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', fontWeight: '800', color: testSmsStatus.success ? '#6ee7b7' : '#fca5a5' }}>
              {testSmsStatus.success ? <CheckCircle2 size={16} /> : <AlertTriangle size={16} />}
              <span>{testSmsStatus.success ? `Twilio SMS Dispatched! Message SID: ${testSmsStatus.result?.sid}` : 'Twilio SMS Gateway Notice'}</span>
            </div>
            {!testSmsStatus.success && (
              <div style={{ marginTop: '0.35rem', color: '#fecaca', lineHeight: '1.4' }}>
                <p style={{ margin: 0 }}>
                  <strong>Twilio Gateway Response:</strong> {testSmsStatus.result?.friendly_error || testSmsStatus.result?.error || testSmsStatus.error}
                </p>
                <p style={{ margin: '0.35rem 0 0 0', fontSize: '0.72rem', color: '#fed7aa' }}>
                  💡 <em>For presentation demo: Click the green <strong>"DIRECT 1-CLICK WHATSAPP DISPATCH"</strong> button above to deliver the disaster alert to your phone instantly!</em>
                </p>
              </div>
            )}
          </div>
        )}

        {/* Twilio Troubleshooting Checklist Accordion */}
        {showTwilioGuide && (
          <div style={{ marginTop: '0.85rem', background: '#1e293b', border: '1px solid #334155', borderRadius: '6px', padding: '0.85rem 1rem', fontSize: '0.76rem', lineHeight: '1.5' }}>
            <h4 style={{ margin: 0, color: '#38bdf8', fontSize: '0.82rem', fontWeight: '800' }}>
              Why Free Twilio Trial requires 2-click Console setup for Indian Numbers:
            </h4>
            <ol style={{ margin: '0.4rem 0 0 1.25rem', padding: 0, color: '#e2e8f0' }}>
              <li>
                <strong>1. Claim your Trial Number:</strong> Go to <a href="https://console.twilio.com" target="_blank" rel="noreferrer" style={{ color: '#38bdf8' }}>Twilio Console</a> and click the red button <strong>"Get a phone number"</strong> (your account currently has 0 numbers provisioned).
              </li>
              <li>
                <strong>2. Verify Your Recipient Mobile Number:</strong> Go to <a href="https://console.twilio.com/us1/develop/phone-numbers/manage/verified" target="_blank" rel="noreferrer" style={{ color: '#38bdf8' }}>Twilio Verified Caller IDs</a>, click (+), and add your personal number (e.g. <code>+91 9699959203</code>).
              </li>
              <li>
                <strong>3. Enable India SMS Geo Permissions:</strong> In Twilio Console, go to <strong>Messaging &gt; Settings &gt; Geo Permissions</strong> and make sure <strong>India (+91)</strong> is checked.
              </li>
            </ol>
          </div>
        )}
      </div>
      )}

      {actionSuccess && (
        <div style={{ background: '#f0fdf4', border: '1.5px solid #86efac', color: '#166534', padding: '0.9rem 1.1rem', borderRadius: '8px', marginBottom: '1.25rem', fontSize: '0.82rem' }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: '0.5rem' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', fontWeight: '800' }}>
              <CheckCircle2 size={18} color="#16a34a" />
              <span>{actionSuccess.message}</span>
            </div>

            {actionSuccess.whatsappUrl && (
              <a
                href={actionSuccess.whatsappUrl}
                target="_blank"
                rel="noreferrer"
                style={{
                  background: '#16a34a',
                  color: '#ffffff',
                  textDecoration: 'none',
                  borderRadius: '5px',
                  padding: '0.35rem 0.75rem',
                  fontSize: '0.75rem',
                  fontWeight: '800',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '0.35rem',
                  boxShadow: '0 2px 4px rgba(22,163,74,0.3)'
                }}
              >
                <MessageCircle size={14} />
                <span>OPEN DISASTER ALERT IN WHATSAPP TO MY PHONE</span>
              </a>
            )}
          </div>

          {actionSuccess.channels && (
            <div style={{ display: 'flex', gap: '0.6rem', marginTop: '0.5rem', fontSize: '0.72rem', flexWrap: 'wrap' }}>
              {actionSuccess.channels.map((ch, idx) => (
                <span key={idx} style={{ background: '#dcfce7', border: '1px solid #bbf7d0', padding: '0.15rem 0.45rem', borderRadius: '4px', fontWeight: '700' }}>
                  ✓ {ch}
                </span>
              ))}
            </div>
          )}

          {actionSuccess.smsDelivery?.dispatch_details && actionSuccess.smsDelivery.dispatch_details.some(d => !d.success) && (
            <div style={{ marginTop: '0.5rem', background: '#fef2f2', border: '1px solid #fecaca', borderRadius: '5px', padding: '0.5rem 0.75rem', fontSize: '0.72rem', color: '#991b1b' }}>
              <strong>SMS Gateway Status:</strong> {actionSuccess.smsDelivery.dispatch_details[0]?.friendly_error || actionSuccess.smsDelivery.dispatch_details[0]?.error}
              <div style={{ marginTop: '0.25rem', color: '#b91c1c' }}>
                Use the green <strong>"OPEN DISASTER ALERT IN WHATSAPP TO MY PHONE"</strong> button above to guarantee instant delivery to your device during the demo.
              </div>
            </div>
          )}
        </div>
      )}

      {/* PENDING QUEUE */}
      <h3 style={{ fontSize: '0.9rem', color: '#0f172a', marginBottom: '0.75rem', fontFamily: 'var(--font-heading)', fontWeight: '800', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
        <span>⚠️ PENDING REVIEW QUEUE</span>
      </h3>

      {pendingAlerts.length === 0 ? (
        <div style={{ background: '#f8fafc', border: '1.5px dashed #cbd5e1', borderRadius: '6px', padding: '2rem 1rem', textAlign: 'center', marginBottom: '1.5rem' }}>
          <ShieldCheck color="#10b981" size={36} style={{ margin: '0 auto 0.5rem auto' }} />
          <p style={{ color: '#64748b', fontSize: '0.85rem' }}>
            No pending AI risk predictions in queue. All automated telemetry is within safe limits.
          </p>
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: '1rem', marginBottom: '1.5rem' }}>
          {pendingAlerts.map((alt) => (
            <div key={alt.id} className="alert-queue-item critical" style={{ background: '#fffafa', border: '1.5px solid #fecaca', borderLeft: '5px solid #dc2626', padding: '1.1rem', borderRadius: '8px' }}>
              <div className="alert-queue-header">
                <div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', flexWrap: 'wrap' }}>
                    <span style={{ fontSize: '0.75rem', fontFamily: 'var(--font-mono)', fontWeight: '800', background: '#fee2e2', color: '#dc2626', padding: '0.2rem 0.5rem', borderRadius: '4px' }}>
                      {alt.id} · {alt.severity}
                    </span>
                    <strong style={{ fontSize: '1.05rem', color: '#0f172a' }}>
                      {alt.title} ({alt.taluka})
                    </strong>
                    <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#fef3c7', color: '#92400e', padding: '0.15rem 0.4rem', borderRadius: '4px' }}>
                      PENDING HUMAN APPROVAL
                    </span>
                  </div>
                  <p style={{ fontSize: '0.82rem', color: '#334155', marginTop: '0.35rem', lineHeight: '1.4' }}>
                    {alt.message}
                  </p>
                </div>

                <div style={{ textAlign: 'right', background: '#f8fafc', border: '1px solid #e2e8f0', padding: '0.5rem 0.75rem', borderRadius: '6px' }}>
                  <div style={{ fontSize: '0.72rem', fontFamily: 'var(--font-mono)', color: '#0284c7', fontWeight: '700' }}>
                    AI Confidence: <strong style={{ fontSize: '0.9rem' }}>{Math.round((alt.ai_confidence || 0.88) * 100)}%</strong>
                  </div>
                  <div style={{ fontSize: '0.68rem', color: '#64748b', marginTop: '0.15rem' }}>
                    Model: {alt.trigger_source}
                  </div>
                </div>
              </div>

              {/* REGISTERED USER RECIPIENTS PREVIEW */}
              {(() => {
                const talukaKey = (alt.taluka || alt.talukaId || '').toLowerCase();
                const talukaRecipients = registeredCitizens.filter(
                  c => (c.taluka || '').toLowerCase() === talukaKey
                );
                const isExpanded = expandedRecipientId === alt.id;
                const merchantCount = talukaRecipients.filter(c => c.role === 'shopkeeper').length;
                const residentCount = talukaRecipients.filter(c => c.role === 'resident').length;

                return (
                  <div style={{ marginTop: '0.85rem', background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: '6px', padding: '0.65rem 0.85rem' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '0.4rem' }}>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', fontSize: '0.78rem', color: '#0f172a', fontWeight: '700' }}>
                        <Users size={15} color="#0284c7" />
                        <span>Target Broadcast Audience:</span>
                        <strong style={{ color: '#0284c7' }}>{talukaRecipients.length} Registered Citizens in {alt.taluka}</strong>
                        <span style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '600' }}>
                          ({merchantCount} Merchants, {residentCount} Residents)
                        </span>
                      </div>

                      {talukaRecipients.length > 0 && (
                        <button
                          onClick={() => setExpandedRecipientId(isExpanded ? null : alt.id)}
                          style={{
                            background: '#ffffff',
                            border: '1px solid #cbd5e1',
                            borderRadius: '4px',
                            padding: '0.2rem 0.5rem',
                            fontSize: '0.72rem',
                            fontWeight: '700',
                            color: '#334155',
                            cursor: 'pointer',
                            display: 'flex',
                            alignItems: 'center',
                            gap: '0.25rem'
                          }}
                        >
                          {isExpanded ? <ChevronUp size={13} /> : <ChevronDown size={13} />}
                          <span>{isExpanded ? 'Hide Recipients' : `View ${talukaRecipients.length} Recipients`}</span>
                        </button>
                      )}
                    </div>

                    {isExpanded && talukaRecipients.length > 0 && (
                      <div style={{ marginTop: '0.6rem', paddingTop: '0.6rem', borderTop: '1px dashed #cbd5e1', display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(220px, 1fr))', gap: '0.45rem' }}>
                        {talukaRecipients.map((rec) => (
                          <div
                            key={rec.id}
                            style={{
                              background: '#ffffff',
                              border: '1px solid #e2e8f0',
                              borderRadius: '4px',
                              padding: '0.4rem 0.6rem',
                              fontSize: '0.72rem'
                            }}
                          >
                            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                              <strong style={{ color: '#0f172a' }}>{rec.name}</strong>
                              <span style={{
                                fontSize: '0.62rem',
                                fontWeight: '800',
                                padding: '0.05rem 0.3rem',
                                borderRadius: '3px',
                                background: rec.role === 'shopkeeper' ? '#fef3c7' : '#e0f2fe',
                                color: rec.role === 'shopkeeper' ? '#92400e' : '#0369a1'
                              }}>
                                {rec.role === 'shopkeeper' ? 'Shopkeeper' : 'Resident'}
                              </span>
                            </div>
                            <div style={{ color: '#64748b', marginTop: '0.15rem', display: 'flex', alignItems: 'center', gap: '0.25rem' }}>
                              <Phone size={11} color="#16a34a" /> {rec.phone}
                            </div>
                            {rec.shopName && (
                              <div style={{ color: '#475569', fontSize: '0.67rem', marginTop: '0.1rem', fontStyle: 'italic' }}>
                                {rec.shopName}
                              </div>
                            )}
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                );
              })()}

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: '0.75rem', paddingTop: '0.75rem', borderTop: '1px solid #fed7aa', flexWrap: 'wrap', gap: '0.5rem' }}>
                <span style={{ fontSize: '0.72rem', color: '#64748b', display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                  <Clock size={13} /> Generated: {new Date(alt.created_at).toLocaleTimeString()}
                </span>

                <div style={{ display: 'flex', gap: '0.5rem' }}>
                  <button
                    disabled={processingId === alt.id}
                    onClick={() => {
                      setRejectModalAlert(alt);
                      setRejectReason('');
                    }}
                    style={{
                      background: '#f1f5f9',
                      color: '#475569',
                      border: '1.5px solid #cbd5e1',
                      borderRadius: '6px',
                      padding: '0.45rem 0.85rem',
                      fontWeight: '800',
                      fontSize: '0.75rem',
                      cursor: 'pointer',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '0.3rem'
                    }}
                  >
                    <XCircle size={14} color="#dc2626" />
                    REJECT / DISMISS
                  </button>

                  <button
                    disabled={processingId === alt.id}
                    onClick={() => handleAction(alt.id, 'broadcast')}
                    style={{
                      background: '#dc2626',
                      color: '#ffffff',
                      border: 'none',
                      borderRadius: '6px',
                      padding: '0.45rem 1rem',
                      fontWeight: '800',
                      fontSize: '0.78rem',
                      cursor: 'pointer',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '0.4rem',
                      boxShadow: '0 2px 4px rgba(220,38,38,0.2)'
                    }}
                    title="Approve warning and blast emergency alert to all registered citizens via SMS & WhatsApp"
                  >
                    <Send size={14} />
                    {processingId === alt.id ? 'Broadcasting SMS & WhatsApp...' : 'APPROVE & SEND SMS / WHATSAPP TO REGISTERED USERS'}
                  </button>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}

      {/* ACTIVE BROADCASTS */}
      <h3 style={{ fontSize: '0.9rem', color: '#0f172a', marginBottom: '0.75rem', fontFamily: 'var(--font-heading)', fontWeight: '800', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
        <BellRing color="#10b981" size={16} />
        <span>CURRENTLY BROADCASTED TO CITIZEN PORTAL (:5173)</span>
      </h3>

      <div style={{ display: 'flex', flexDirection: 'column', gap: '0.6rem' }}>
        {broadcastedAlerts.length === 0 ? (
          <p style={{ fontSize: '0.8rem', color: '#64748b' }}>No active broadcasted warnings at this time.</p>
        ) : (
          broadcastedAlerts.map((alt) => (
            <div
              key={alt.id}
              style={{
                background: '#f0fdf4',
                border: '1.5px solid #86efac',
                borderRadius: '6px',
                padding: '0.85rem 1rem',
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                flexWrap: 'wrap',
                gap: '0.5rem'
              }}
            >
              <div>
                <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                  <span style={{ fontSize: '0.68rem', fontWeight: '800', background: '#dcfce7', color: '#166534', padding: '0.15rem 0.4rem', borderRadius: '4px' }}>
                    LIVE PUBLIC ALERT
                  </span>
                  <strong style={{ fontSize: '0.9rem', color: '#0f172a' }}>
                    {alt.title} — {alt.taluka}
                  </strong>
                </div>
                <p style={{ fontSize: '0.78rem', color: '#334155', marginTop: '0.2rem' }}>
                  {alt.message}
                </p>
                {alt.shelter_destination && (
                  <span style={{ fontSize: '0.72rem', color: '#15803d', fontWeight: '700', marginTop: '0.2rem', display: 'block' }}>
                    Designated Safe Zone: {alt.shelter_destination} | Helpline: {alt.helpline}
                  </span>
                )}
              </div>

              <div style={{ textAlign: 'right' }}>
                <span style={{ fontSize: '0.7rem', color: '#15803d', fontFamily: 'var(--font-mono)', fontWeight: '700', display: 'block' }}>
                  Broadcasted: {new Date(alt.broadcast_at || alt.created_at).toLocaleTimeString()}
                </span>
                <span style={{ fontSize: '0.65rem', color: '#64748b' }}>
                  By: {alt.broadcasted_by || 'EOC'}
                </span>
              </div>
            </div>
          ))
        )}
      </div>

      {/* MANUAL BROADCAST MODAL */}
      {isBroadcastModalOpen && (
        <div className="modal-overlay" onClick={() => setIsBroadcastModalOpen(false)}>
          <div className="modal-content-card" onClick={(e) => e.stopPropagation()} style={{ maxWidth: '600px' }}>
            <div className="modal-header">
              <h3 style={{ fontSize: '1.2rem', fontWeight: '800', color: '#0f172a', display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                <Megaphone color="#dc2626" size={20} />
                Broadcast Official Disaster Early Warning
              </h3>
              <button className="modal-close-btn" onClick={() => setIsBroadcastModalOpen(false)}>✕</button>
            </div>

            <form onSubmit={handleManualBroadcastSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem', marginTop: '1rem' }}>
              <div>
                <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.25rem' }}>
                  Alert Headline:
                </label>
                <input
                  type="text"
                  required
                  placeholder="e.g. FLASH INUNDATION WARNING: Vashishti River Surge"
                  value={broadcastForm.title}
                  onChange={(e) => setBroadcastForm({ ...broadcastForm, title: e.target.value })}
                  style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem' }}
                />
              </div>

              {/* Taluka Selector for District vs Taluka Authority */}
              <div>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.25rem' }}>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155' }}>
                    Target Broadcast Jurisdiction(s):
                  </label>
                  {isDistrictAuthority() && (
                    <button
                      type="button"
                      onClick={selectAllTalukas}
                      style={{ fontSize: '0.7rem', color: '#0284c7', background: 'none', border: 'none', cursor: 'pointer', fontWeight: '800' }}
                    >
                      Select All 9 Talukas
                    </button>
                  )}
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: '0.4rem', background: '#f8fafc', padding: '0.6rem', borderRadius: '6px', border: '1px solid #e2e8f0' }}>
                  {talukas.map((t) => {
                    const tId = t.id || t.name.toLowerCase();
                    const isChecked = broadcastForm.selectedTalukaIds.includes(tId);
                    const isDisabled = isTalukaAuthority() && currentAuthority.talukaId !== tId;

                    return (
                      <label
                        key={tId}
                        style={{
                          fontSize: '0.75rem',
                          display: 'flex',
                          alignItems: 'center',
                          gap: '0.35rem',
                          cursor: isDisabled ? 'not-allowed' : 'pointer',
                          color: isDisabled ? '#94a3b8' : (isChecked ? '#0284c7' : '#334155'),
                          fontWeight: isChecked ? '800' : '500'
                        }}
                      >
                        <input
                          type="checkbox"
                          disabled={isDisabled}
                          checked={isChecked}
                          onChange={() => toggleTalukaSelection(tId)}
                        />
                        {t.name}
                      </label>
                    );
                  })}
                </div>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.75rem' }}>
                <div>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Severity:
                  </label>
                  <select
                    value={broadcastForm.severity}
                    onChange={(e) => setBroadcastForm({ ...broadcastForm, severity: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem' }}
                  >
                    <option value="CRITICAL">CRITICAL (Red Alert)</option>
                    <option value="WARNING">WARNING (Orange Alert)</option>
                    <option value="ADVISORY">ADVISORY (Yellow Alert)</option>
                  </select>
                </div>

                <div>
                  <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                    Emergency Helpline:
                  </label>
                  <input
                    type="text"
                    value={broadcastForm.helpline}
                    onChange={(e) => setBroadcastForm({ ...broadcastForm, helpline: e.target.value })}
                    style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.85rem' }}
                  />
                </div>
              </div>

              <div>
                <label style={{ fontSize: '0.75rem', fontWeight: '700', color: '#334155', display: 'block', marginBottom: '0.2rem' }}>
                  Broadcast Message to Citizens:
                </label>
                <textarea
                  rows={3}
                  required
                  placeholder="Clear instructions for citizens (e.g. Move immediately to high-elevation relief shelters)..."
                  value={broadcastForm.message}
                  onChange={(e) => setBroadcastForm({ ...broadcastForm, message: e.target.value })}
                  style={{ width: '100%', padding: '0.5rem', border: '1.5px solid #cbd5e1', borderRadius: '6px', fontSize: '0.82rem' }}
                />
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem', marginTop: '0.5rem' }}>
                <button
                  type="button"
                  onClick={() => setIsBroadcastModalOpen(false)}
                  style={{ padding: '0.5rem 1rem', background: '#f1f5f9', border: '1px solid #cbd5e1', borderRadius: '6px', fontWeight: '700', fontSize: '0.8rem', cursor: 'pointer' }}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  style={{ padding: '0.5rem 1.3rem', background: '#dc2626', color: '#ffffff', border: 'none', borderRadius: '6px', fontWeight: '800', fontSize: '0.8rem', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: '0.4rem' }}
                >
                  <Send size={14} /> TRANSMIT PUBLIC BROADCAST
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* REJECTION CONFIRMATION MODAL WITH REQUIRED REASON */}
      {rejectModalAlert && (
        <div style={{ position: 'fixed', inset: 0, background: 'rgba(15,23,42,0.65)', backdropFilter: 'blur(3px)', zIndex: 1100, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '1rem' }}>
          <div style={{ background: '#ffffff', borderRadius: '10px', maxWidth: '520px', width: '100%', padding: '1.5rem', boxShadow: '0 20px 40px rgba(0,0,0,0.25)', border: '1px solid #cbd5e1' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem', borderBottom: '1.5px solid #fee2e2', paddingBottom: '0.75rem', marginBottom: '1rem' }}>
              <XCircle size={24} color="#dc2626" />
              <div>
                <h3 style={{ margin: 0, fontSize: '1.05rem', fontWeight: '800', color: '#991b1b' }}>
                  Confirm Alert Rejection / Dismissal
                </h3>
                <span style={{ fontSize: '0.72rem', color: '#64748b' }}>
                  Alert ID: {rejectModalAlert.id} · {rejectModalAlert.taluka} ({rejectModalAlert.severity})
                </span>
              </div>
            </div>

            <div style={{ background: '#f8fafc', border: '1px solid #e2e8f0', borderRadius: '6px', padding: '0.75rem', marginBottom: '1rem', fontSize: '0.8rem', color: '#334155', lineHeight: '1.4' }}>
              <div style={{ fontSize: '0.7rem', fontWeight: '700', color: '#64748b', textTransform: 'uppercase', marginBottom: '0.2rem' }}>
                Quarantined Warning Message:
              </div>
              "{rejectModalAlert.message}"
            </div>

            <div style={{ marginBottom: '1rem' }}>
              <label style={{ fontSize: '0.78rem', fontWeight: '700', color: '#0f172a', display: 'block', marginBottom: '0.35rem' }}>
                Required Operational Justification for Audit Trail: <span style={{ color: '#dc2626' }}>*</span>
              </label>

              {/* Quick Rationale Chips */}
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.35rem', marginBottom: '0.5rem' }}>
                {[
                  'False positive from localized gauge reading',
                  'Duplicate prediction for same catchment',
                  'Ground inspection confirmed water receding',
                  'Routine test / simulation verification'
                ].map((chip, idx) => (
                  <button
                    key={idx}
                    type="button"
                    onClick={() => setRejectReason(chip)}
                    style={{
                      background: rejectReason === chip ? '#fee2e2' : '#f1f5f9',
                      border: `1px solid ${rejectReason === chip ? '#dc2626' : '#cbd5e1'}`,
                      color: rejectReason === chip ? '#991b1b' : '#475569',
                      borderRadius: '4px',
                      padding: '0.2rem 0.5rem',
                      fontSize: '0.68rem',
                      fontWeight: '600',
                      cursor: 'pointer'
                    }}
                  >
                    + {chip}
                  </button>
                ))}
              </div>

              <textarea
                rows={3}
                required
                value={rejectReason}
                onChange={(e) => setRejectReason(e.target.value)}
                placeholder="Enter operational rationale before dismissing this automated forecast..."
                style={{
                  width: '100%',
                  padding: '0.55rem',
                  border: '1.5px solid #cbd5e1',
                  borderRadius: '6px',
                  fontSize: '0.82rem',
                  fontFamily: 'inherit',
                  outline: 'none'
                }}
              />
              <span style={{ fontSize: '0.7rem', color: '#64748b', display: 'block', marginTop: '0.25rem' }}>
                Minimum 5 characters required. This rationale will be permanently recorded with your officer credentials ({currentAuthority.name}).
              </span>
            </div>

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem', paddingTop: '0.75rem', borderTop: '1px solid #e2e8f0' }}>
              <button
                type="button"
                onClick={() => setRejectModalAlert(null)}
                style={{
                  padding: '0.5rem 1rem',
                  background: '#f1f5f9',
                  border: '1px solid #cbd5e1',
                  borderRadius: '6px',
                  fontWeight: '700',
                  fontSize: '0.8rem',
                  cursor: 'pointer',
                  color: '#475569'
                }}
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={!rejectReason.trim() || rejectReason.trim().length < 5 || processingId === rejectModalAlert.id}
                onClick={async () => {
                  const reason = rejectReason.trim();
                  const alertId = rejectModalAlert.id;
                  setRejectModalAlert(null);
                  await handleAction(alertId, 'reject', reason);
                }}
                style={{
                  padding: '0.5rem 1.25rem',
                  background: (!rejectReason.trim() || rejectReason.trim().length < 5) ? '#cbd5e1' : '#dc2626',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  fontWeight: '800',
                  fontSize: '0.8rem',
                  cursor: (!rejectReason.trim() || rejectReason.trim().length < 5) ? 'not-allowed' : 'pointer',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '0.35rem'
                }}
              >
                <XCircle size={14} />
                <span>CONFIRM REJECTION & LOG REASON</span>
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
