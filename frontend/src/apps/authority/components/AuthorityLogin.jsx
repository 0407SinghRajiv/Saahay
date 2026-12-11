import React, { useState } from 'react';
import { Shield, Lock, User, MapPin, Eye, EyeOff, AlertCircle, ArrowRight, ShieldCheck } from 'lucide-react';
import { useAuthority } from '../../../context/AuthorityContext';

// Suggested User IDs per jurisdiction
const SUGGESTIONS = {
  district: { user: 'ddmo_ratnagiri', label: 'District HQ (DDMO)' },
  chiplun: { user: 'tehsildar_chiplun', label: 'Chiplun Incident Command' },
  khed: { user: 'tehsildar_khed', label: 'Khed Incident Command' },
  sangameshwar: { user: 'tehsildar_sangameshwar', label: 'Sangameshwar Incident Command' },
  ratnagiri: { user: 'tehsildar_ratnagiri', label: 'Ratnagiri Incident Command' },
  guhagar: { user: 'tehsildar_guhagar', label: 'Guhagar Incident Command' },
  dapoli: { user: 'tehsildar_dapoli', label: 'Dapoli Incident Command' },
  mandangad: { user: 'tehsildar_mandangad', label: 'Mandangad Incident Command' },
  lanja: { user: 'tehsildar_lanja', label: 'Lanja Incident Command' },
  rajapur: { user: 'tehsildar_rajapur', label: 'Rajapur Incident Command' }
};

export const AuthorityLogin = () => {
  const { loginAuthority } = useAuthority();

  const [selectedTaluka, setSelectedTaluka] = useState('district');
  const [userId, setUserId] = useState(SUGGESTIONS['district'].user);
  const [password, setPassword] = useState('password123');
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState(null);
  const [loading, setLoading] = useState(false);

  // Auto-populate recommended User ID when Taluka selection changes
  const handleTalukaChange = (e) => {
    const val = e.target.value;
    setSelectedTaluka(val);
    setError(null);
    if (SUGGESTIONS[val]) {
      setUserId(SUGGESTIONS[val].user);
      if (!password) setPassword('password123');
    }
  };

  const handleQuickFill = (scopeKey) => {
    setSelectedTaluka(scopeKey);
    if (SUGGESTIONS[scopeKey]) {
      setUserId(SUGGESTIONS[scopeKey].user);
      setPassword('password123');
    }
    setError(null);
  };

  const handleLogin = async (e) => {
    e.preventDefault();
    setError(null);

    if (!userId.trim()) {
      setError('Please enter your Official User ID or Official Email.');
      return;
    }
    if (!password.trim()) {
      setError('Please enter your password.');
      return;
    }

    setLoading(true);

    try {
      const res = await loginAuthority(selectedTaluka, userId.trim(), password);
      if (!res || !res.success) {
        setError(res?.message || 'Authentication failed. Please verify jurisdiction and credentials.');
      }
    } catch (err) {
      console.error('Login error:', err);
      setError(err?.message || 'An error occurred during Supabase authentication.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div style={{
      minHeight: '100vh',
      background: 'linear-gradient(135deg, #0f172a 0%, #1e293b 50%, #0f172a 100%)',
      display: 'flex',
      flexDirection: 'column',
      justifyContent: 'center',
      alignItems: 'center',
      padding: '2rem 1rem',
      fontFamily: 'var(--font-sans, "Plus Jakarta Sans", sans-serif)'
    }}>
      {/* Container Box */}
      <div style={{
        width: '100%',
        maxWidth: '520px',
        background: '#ffffff',
        borderRadius: '16px',
        boxShadow: '0 25px 50px -12px rgba(0, 0, 0, 0.4), 0 0 0 1px rgba(255,255,255,0.1)',
        overflow: 'hidden',
        border: '2px solid #334155'
      }}>
        {/* Header Ribbon */}
        <div style={{
          background: '#0f172a',
          padding: '1.75rem 2rem',
          color: '#ffffff',
          display: 'flex',
          alignItems: 'center',
          gap: '1rem',
          borderBottom: '3px solid #0284c7'
        }}>
          <div style={{
            background: 'linear-gradient(135deg, #0284c7 0%, #0369a1 100%)',
            color: '#ffffff',
            borderRadius: '12px',
            width: '52px',
            height: '52px',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            boxShadow: '0 4px 12px rgba(2, 132, 199, 0.35)',
            flexShrink: 0
          }}>
            <Shield size={30} />
          </div>
          <div>
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
              <span style={{
                fontSize: '0.65rem',
                fontFamily: 'var(--font-mono, monospace)',
                background: '#dc2626',
                color: '#ffffff',
                fontWeight: '800',
                padding: '0.15rem 0.45rem',
                borderRadius: '4px',
                letterSpacing: '0.05em'
              }}>
                OFFICIAL USE ONLY
              </span>
              <span style={{ fontSize: '0.7rem', color: '#94a3b8', fontWeight: '600' }}>
                DISTRICT EOC PORTAL
              </span>
            </div>
            <h1 style={{
              fontSize: '1.25rem',
              fontWeight: '800',
              margin: '0.2rem 0 0 0',
              letterSpacing: '-0.02em',
              color: '#f8fafc'
            }}>
              SAHAAY Incident Command
            </h1>
            <p style={{ fontSize: '0.75rem', color: '#cbd5e1', margin: 0 }}>
              Ratnagiri District Disaster Management Authority
            </p>
          </div>
        </div>

        {/* Login Form Body */}
        <div style={{ padding: '2rem' }}>
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: '0.3rem' }}>
              <h2 style={{ fontSize: '1.1rem', fontWeight: '800', color: '#0f172a', margin: 0 }}>
                Authority Portal Authentication
              </h2>
              <span style={{
                fontSize: '0.68rem',
                fontWeight: '700',
                color: '#059669',
                background: '#ecfdf5',
                border: '1px solid #a7f3d0',
                padding: '0.15rem 0.45rem',
                borderRadius: '4px',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.25rem'
              }}>
                ⚡ Supabase Auth
              </span>
            </div>
            <p style={{ fontSize: '0.8rem', color: '#64748b', margin: 0 }}>
              Select your jurisdiction and sign in with your official incident commander credentials or government email.
            </p>

          {error && (
            <div style={{
              background: '#fef2f2',
              border: '1.5px solid #f87171',
              borderRadius: '8px',
              padding: '0.75rem 1rem',
              marginBottom: '1.25rem',
              display: 'flex',
              alignItems: 'center',
              gap: '0.6rem',
              color: '#991b1b',
              fontSize: '0.82rem',
              fontWeight: '600'
            }}>
              <AlertCircle size={18} color="#dc2626" style={{ flexShrink: 0 }} />
              <span>{error}</span>
            </div>
          )}

          <form onSubmit={handleLogin} style={{ display: 'flex', flexDirection: 'column', gap: '1.1rem' }}>
            {/* 1. TALUKA / JURISDICTION DROPDOWN */}
            <div>
              <label style={{
                display: 'flex',
                alignItems: 'center',
                gap: '0.35rem',
                fontSize: '0.8rem',
                fontWeight: '700',
                color: '#334155',
                marginBottom: '0.4rem'
              }}>
                <MapPin size={15} color="#0284c7" />
                <span>Select Jurisdiction / Taluka Command:</span>
              </label>
              <select
                value={selectedTaluka}
                onChange={handleTalukaChange}
                style={{
                  width: '100%',
                  padding: '0.75rem 0.9rem',
                  fontSize: '0.88rem',
                  fontWeight: '700',
                  color: '#0f172a',
                  background: '#f8fafc',
                  border: '2px solid #cbd5e1',
                  borderRadius: '8px',
                  outline: 'none',
                  cursor: 'pointer',
                  transition: 'border-color 0.2s'
                }}
                onFocus={(e) => (e.target.style.borderColor = '#0284c7')}
                onBlur={(e) => (e.target.style.borderColor = '#cbd5e1')}
              >
                <option value="district">📍 District HQ — All 9 Talukas (DDMO Command)</option>
                <option disabled>────────────────────────────</option>
                <option value="chiplun">Chiplun Taluka Command (Tehsildar / EOC)</option>
                <option value="khed">Khed Taluka Command (Tehsildar / EOC)</option>
                <option value="sangameshwar">Sangameshwar Taluka Command (Tehsildar / EOC)</option>
                <option value="ratnagiri">Ratnagiri Taluka Command (Tehsildar / EOC)</option>
                <option value="guhagar">Guhagar Taluka Command (Tehsildar / EOC)</option>
                <option value="dapoli">Dapoli Taluka Command (Tehsildar / EOC)</option>
                <option value="mandangad">Mandangad Taluka Command (Tehsildar / EOC)</option>
                <option value="lanja">Lanja Taluka Command (Tehsildar / EOC)</option>
                <option value="rajapur">Rajapur Taluka Command (Tehsildar / EOC)</option>
              </select>
            </div>

            {/* 2. USER ID / OFFICER CODE */}
            <div>
              <label style={{
                display: 'flex',
                alignItems: 'center',
                gap: '0.35rem',
                fontSize: '0.8rem',
                fontWeight: '700',
                color: '#334155',
                marginBottom: '0.4rem'
              }}>
                <User size={15} color="#0284c7" />
                <span>Official User ID / Officer Code:</span>
              </label>
              <input
                type="text"
                value={userId}
                onChange={(e) => setUserId(e.target.value)}
                placeholder="e.g. ddmo_ratnagiri or tehsildar_chiplun"
                required
                style={{
                  width: '100%',
                  boxSizing: 'border-box',
                  padding: '0.75rem 0.9rem',
                  fontSize: '0.88rem',
                  color: '#0f172a',
                  background: '#f8fafc',
                  border: '2px solid #cbd5e1',
                  borderRadius: '8px',
                  outline: 'none',
                  fontFamily: 'var(--font-mono, monospace)',
                  fontWeight: '600',
                  transition: 'border-color 0.2s'
                }}
                onFocus={(e) => (e.target.style.borderColor = '#0284c7')}
                onBlur={(e) => (e.target.style.borderColor = '#cbd5e1')}
              />
            </div>

            {/* 3. PASSWORD FIELD */}
            <div>
              <label style={{
                display: 'flex',
                alignItems: 'center',
                gap: '0.35rem',
                fontSize: '0.8rem',
                fontWeight: '700',
                color: '#334155',
                marginBottom: '0.4rem'
              }}>
                <Lock size={15} color="#0284c7" />
                <span>Secure Password:</span>
              </label>
              <div style={{ position: 'relative' }}>
                <input
                  type={showPassword ? 'text' : 'password'}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="••••••••••••"
                  required
                  style={{
                    width: '100%',
                    boxSizing: 'border-box',
                    padding: '0.75rem 2.5rem 0.75rem 0.9rem',
                    fontSize: '0.88rem',
                    color: '#0f172a',
                    background: '#f8fafc',
                    border: '2px solid #cbd5e1',
                    borderRadius: '8px',
                    outline: 'none',
                    transition: 'border-color 0.2s'
                  }}
                  onFocus={(e) => (e.target.style.borderColor = '#0284c7')}
                  onBlur={(e) => (e.target.style.borderColor = '#cbd5e1')}
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  style={{
                    position: 'absolute',
                    right: '0.75rem',
                    top: '50%',
                    transform: 'translateY(-50%)',
                    background: 'none',
                    border: 'none',
                    color: '#64748b',
                    cursor: 'pointer',
                    padding: '0.2rem',
                    display: 'flex',
                    alignItems: 'center'
                  }}
                  title={showPassword ? 'Hide password' : 'Show password'}
                >
                  {showPassword ? <EyeOff size={18} /> : <Eye size={18} />}
                </button>
              </div>
            </div>

            {/* SUBMIT BUTTON */}
            <button
              type="submit"
              disabled={loading}
              style={{
                marginTop: '0.5rem',
                background: 'linear-gradient(135deg, #0284c7 0%, #0369a1 100%)',
                color: '#ffffff',
                border: 'none',
                borderRadius: '8px',
                padding: '0.85rem 1.25rem',
                fontSize: '0.92rem',
                fontWeight: '800',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: '0.5rem',
                boxShadow: '0 4px 12px rgba(2, 132, 199, 0.35)',
                transition: 'transform 0.15s ease, box-shadow 0.15s ease'
              }}
              onMouseEnter={(e) => (e.target.style.transform = 'translateY(-1px)')}
              onMouseLeave={(e) => (e.target.style.transform = 'translateY(0)')}
            >
              <ShieldCheck size={18} />
              <span>{loading ? 'AUTHENTICATING...' : 'SIGN IN TO COMMAND CENTER'}</span>
              <ArrowRight size={16} />
            </button>
          </form>

          {/* Quick Demo Access Pills */}
          <div style={{ marginTop: '1.75rem', borderTop: '1px solid #e2e8f0', paddingTop: '1.25rem' }}>
            <span style={{
              fontSize: '0.7rem',
              fontWeight: '800',
              color: '#64748b',
              textTransform: 'uppercase',
              letterSpacing: '0.05em',
              display: 'block',
              marginBottom: '0.6rem'
            }}>
              Quick 1-Click Role Fill (Demo):
            </span>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: '0.4rem' }}>
              <button
                type="button"
                onClick={() => handleQuickFill('district')}
                style={{
                  background: selectedTaluka === 'district' ? '#fee2e2' : '#f1f5f9',
                  color: selectedTaluka === 'district' ? '#991b1b' : '#334155',
                  border: `1px solid ${selectedTaluka === 'district' ? '#fca5a5' : '#cbd5e1'}`,
                  borderRadius: '6px',
                  padding: '0.35rem 0.65rem',
                  fontSize: '0.72rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                ⭐ District HQ (All Talukas)
              </button>
              <button
                type="button"
                onClick={() => handleQuickFill('chiplun')}
                style={{
                  background: selectedTaluka === 'chiplun' ? '#e0f2fe' : '#f1f5f9',
                  color: selectedTaluka === 'chiplun' ? '#0369a1' : '#334155',
                  border: `1px solid ${selectedTaluka === 'chiplun' ? '#bae6fd' : '#cbd5e1'}`,
                  borderRadius: '6px',
                  padding: '0.35rem 0.65rem',
                  fontSize: '0.72rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                🌊 Chiplun Command
              </button>
              <button
                type="button"
                onClick={() => handleQuickFill('khed')}
                style={{
                  background: selectedTaluka === 'khed' ? '#e0f2fe' : '#f1f5f9',
                  color: selectedTaluka === 'khed' ? '#0369a1' : '#334155',
                  border: `1px solid ${selectedTaluka === 'khed' ? '#bae6fd' : '#cbd5e1'}`,
                  borderRadius: '6px',
                  padding: '0.35rem 0.65rem',
                  fontSize: '0.72rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                🏞️ Khed Command
              </button>
              <button
                type="button"
                onClick={() => handleQuickFill('sangameshwar')}
                style={{
                  background: selectedTaluka === 'sangameshwar' ? '#e0f2fe' : '#f1f5f9',
                  color: selectedTaluka === 'sangameshwar' ? '#0369a1' : '#334155',
                  border: `1px solid ${selectedTaluka === 'sangameshwar' ? '#bae6fd' : '#cbd5e1'}`,
                  borderRadius: '6px',
                  padding: '0.35rem 0.65rem',
                  fontSize: '0.72rem',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                ⛰️ Sangameshwar
              </button>
            </div>
          </div>
        </div>

        {/* Card Footer: Security Scope */}
        <div style={{
          background: '#f8fafc',
          borderTop: '1px solid #e2e8f0',
          padding: '0.85rem 2rem',
          display: 'flex',
          justifyContent: 'center',
          alignItems: 'center',
          fontSize: '0.75rem',
          color: '#64748b',
          fontWeight: '600'
        }}>
          <span>🛡️ Official Government of Maharashtra EOC Command System</span>
        </div>
      </div>

      {/* Official Security Notice */}
      <div style={{
        marginTop: '1.5rem',
        textAlign: 'center',
        color: '#94a3b8',
        fontSize: '0.72rem',
        maxWidth: '450px'
      }}>
        🔒 Government of Maharashtra Disaster Management Operations. Unauthorized access or falsifying disaster early warnings is punishable under the Disaster Management Act, 2005.
      </div>
    </div>
  );
};
