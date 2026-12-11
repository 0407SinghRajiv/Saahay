import React, { useState } from 'react';
import {
  X,
  User,
  Lock,
  Mail,
  Phone,
  MapPin,
  Building,
  ShieldCheck,
  ArrowRight,
  CheckCircle2,
  AlertCircle,
  Inbox
} from 'lucide-react';
import { signUpCitizen, signInCitizen } from '../../../services/supabaseClient';

export const AuthModal = ({ isOpen, onClose, initialMode = 'login', onAuthSuccess }) => {
  const [mode, setMode] = useState(initialMode); // 'login' or 'signup'
  const [userRole, setUserRole] = useState('resident'); // 'resident', 'shopkeeper', 'volunteer'

  const [formData, setFormData] = useState({
    name: '',
    phone: '',
    email: '',
    taluka: 'Chiplun',
    shopName: '',
    password: ''
  });

  const [submitted, setSubmitted] = useState(false);
  const [emailConfirmationRequired, setEmailConfirmationRequired] = useState(false);
  const [loading, setLoading] = useState(false);
  const [authError, setAuthError] = useState(null);

  if (!isOpen) return null;

  const talukas = [
    'Chiplun',
    'Ratnagiri',
    'Khed',
    'Sangameshwar',
    'Lanja',
    'Rajapur',
    'Guhagar',
    'Dapoli',
    'Mandangad'
  ];

  const handleSubmit = async (e) => {
    e.preventDefault();
    setLoading(true);
    setAuthError(null);

    try {
      if (mode === 'signup') {
        if (!formData.email || !formData.email.includes('@')) {
          setAuthError('Please provide a valid Gmail/email address for verification.');
          setLoading(false);
          return;
        }

        const { profile, isEmailConfirmationRequired } = await signUpCitizen({
          name: formData.name,
          phone: formData.phone,
          email: formData.email,
          password: formData.password,
          taluka: formData.taluka,
          role: userRole,
          shopName: formData.shopName
        });

        if (isEmailConfirmationRequired) {
          setEmailConfirmationRequired(true);
        } else {
          setSubmitted(true);
          if (onAuthSuccess) {
            onAuthSuccess(profile);
          }
          setTimeout(() => {
            setSubmitted(false);
            onClose();
          }, 1200);
        }
      } else {
        // Login mode
        const identifier = formData.email || formData.phone;
        const { profile } = await signInCitizen({
          identifier,
          password: formData.password
        });

        setSubmitted(true);
        if (onAuthSuccess) {
          onAuthSuccess(profile);
        }

        setTimeout(() => {
          setSubmitted(false);
          onClose();
        }, 1000);
      }
    } catch (err) {
      console.error('Auth error:', err);
      let errMsg = err.message || 'Authentication failed. Please verify your credentials.';
      if (errMsg.toLowerCase().includes('invalid login credentials')) {
        errMsg = 'Invalid email/mobile number or password. Please try again.';
      } else if (errMsg.toLowerCase().includes('user already registered')) {
        errMsg = 'An account with this email/mobile number already exists. Please log in.';
      } else if (errMsg.toLowerCase().includes('password should be')) {
        errMsg = 'Password must be at least 6 characters long.';
      }
      setAuthError(errMsg);
    } finally {
      setLoading(false);
    }
  };

  const handleFinishVerification = () => {
    setEmailConfirmationRequired(false);
    onClose();
    if (onAuthSuccess) {
      onAuthSuccess({
        email: formData.email,
        name: formData.name || 'Citizen',
        phone: formData.phone,
        taluka: formData.taluka,
        role: userRole
      });
    }
  };

  return (
    <div className="auth-modal-overlay" onClick={onClose}>
      <div className="auth-modal-container" onClick={(e) => e.stopPropagation()}>
        {/* Header */}
        <div className="auth-modal-header">
          <div>
            <div className="auth-modal-badge">
              <ShieldCheck size={14} />
              <span>SAHAAY SECURE ACCESS</span>
            </div>
            <h2 className="auth-modal-title">
              {mode === 'login' ? 'Citizen & Merchant Login' : 'Create Sahaay Safety Account'}
            </h2>
            <p className="auth-modal-sub">
              {mode === 'login'
                ? 'Access real-time early flood alerts & shelter protection in Ratnagiri'
                : 'Join the community disaster warning network for Ratnagiri district'}
            </p>
          </div>
          <button className="auth-modal-close" onClick={onClose} aria-label="Close modal">
            <X size={20} />
          </button>
        </div>

        {/* Verification Email Dispatched State */}
        {emailConfirmationRequired ? (
          <div className="auth-success-state" style={{ padding: '2rem 1.5rem', textAlign: 'center' }}>
            <div
              style={{
                width: '64px',
                height: '64px',
                background: '#e0f2fe',
                borderRadius: '50%',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                margin: '0 auto 1rem auto',
                color: '#0284c7'
              }}
            >
              <Inbox size={32} />
            </div>
            <h3 style={{ fontSize: '1.3rem', fontWeight: '800', color: '#0f172a', margin: '0 0 0.5rem 0' }}>
              Verification Email Sent!
            </h3>
            <p style={{ fontSize: '0.88rem', color: '#475569', lineHeight: '1.5', margin: '0 0 1.25rem 0' }}>
              We have sent an activation email to <strong style={{ color: '#0f172a' }}>{formData.email}</strong>. Please check your inbox and click the confirmation link to complete your setup.
            </p>
            <div style={{ background: '#f8fafc', border: '1.5px solid #e2e8f0', borderRadius: '8px', padding: '0.85rem', marginBottom: '1.25rem', fontSize: '0.8rem', color: '#64748b' }}>
              💡 Check your <strong>Spam/Junk</strong> folder if you don't see it within a minute.
            </div>
            <button
              onClick={handleFinishVerification}
              style={{
                width: '100%',
                background: '#0284c7',
                color: '#ffffff',
                border: 'none',
                borderRadius: '6px',
                padding: '0.75rem',
                fontWeight: '800',
                fontSize: '0.9rem',
                cursor: 'pointer',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                gap: '0.5rem'
              }}
            >
              <span>Continue to Live Safety Dashboard</span>
              <ArrowRight size={16} />
            </button>
          </div>
        ) : submitted ? (
          <div className="auth-success-state">
            <CheckCircle2 size={56} className="auth-success-icon" />
            <h3>{mode === 'login' ? 'Welcome Back!' : 'Registration Successful!'}</h3>
            <p>
              Entering the <strong>{formData.taluka}</strong> Live Safety Dashboard...
            </p>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="auth-form">
            {/* Mode Switcher */}
            <div className="auth-mode-switch">
              <button
                type="button"
                className={`auth-mode-btn ${mode === 'login' ? 'active' : ''}`}
                onClick={() => {
                  setMode('login');
                  setAuthError(null);
                }}
              >
                Log In
              </button>
              <button
                type="button"
                className={`auth-mode-btn ${mode === 'signup' ? 'active' : ''}`}
                onClick={() => {
                  setMode('signup');
                  setAuthError(null);
                }}
              >
                Register
              </button>
            </div>

            {authError && (
              <div
                style={{
                  background: '#fef2f2',
                  border: '1.5px solid #f87171',
                  borderRadius: '8px',
                  padding: '0.75rem 1rem',
                  marginBottom: '1rem',
                  display: 'flex',
                  alignItems: 'center',
                  gap: '0.6rem',
                  color: '#991b1b',
                  fontSize: '0.82rem',
                  fontWeight: '600'
                }}
              >
                <AlertCircle size={18} style={{ flexShrink: 0, color: '#dc2626' }} />
                <span>{authError}</span>
              </div>
            )}

            {/* Role Switcher (Only in Signup) */}
            {mode === 'signup' && (
              <div className="auth-role-selector">
                <label className="auth-field-label">Select Your Profile Type:</label>
                <div className="auth-roles-grid">
                  <button
                    type="button"
                    className={`auth-role-card ${userRole === 'resident' ? 'selected' : ''}`}
                    onClick={() => setUserRole('resident')}
                  >
                    <User size={18} />
                    <div>
                      <strong>Resident / Family</strong>
                      <small>Home safety & shelters</small>
                    </div>
                  </button>

                  <button
                    type="button"
                    className={`auth-role-card ${userRole === 'shopkeeper' ? 'selected' : ''}`}
                    onClick={() => setUserRole('shopkeeper')}
                  >
                    <Building size={18} />
                    <div>
                      <strong>Shopkeeper / Merchant</strong>
                      <small>Inventory & flood loss defense</small>
                    </div>
                  </button>
                </div>
              </div>
            )}

            {/* Inputs for Signup */}
            {mode === 'signup' && (
              <>
                <div className="auth-field">
                  <label className="auth-field-label">Full Name</label>
                  <div className="auth-input-wrap">
                    <User size={16} className="auth-input-icon" />
                    <input
                      type="text"
                      required
                      placeholder="e.g. Ramesh Kadam"
                      value={formData.name}
                      onChange={(e) => setFormData({ ...formData, name: e.target.value })}
                    />
                  </div>
                </div>

                {userRole === 'shopkeeper' && (
                  <div className="auth-field">
                    <label className="auth-field-label">Shop / Business Name & Market Area</label>
                    <div className="auth-input-wrap">
                      <Building size={16} className="auth-input-icon" />
                      <input
                        type="text"
                        required
                        placeholder="e.g. Omkar Electronics, Chiplun Bazar Peth"
                        value={formData.shopName}
                        onChange={(e) => setFormData({ ...formData, shopName: e.target.value })}
                      />
                    </div>
                  </div>
                )}

                <div className="auth-field">
                  <label className="auth-field-label">Email Address (For Verification & Official Reports)</label>
                  <div className="auth-input-wrap">
                    <Mail size={16} className="auth-input-icon" />
                    <input
                      type="email"
                      required
                      placeholder="yourname@gmail.com"
                      value={formData.email}
                      onChange={(e) => setFormData({ ...formData, email: e.target.value })}
                    />
                  </div>
                </div>

                <div className="auth-field">
                  <label className="auth-field-label">Mobile Number (For WhatsApp & SMS Flood Alerts)</label>
                  <div className="auth-input-wrap">
                    <Phone size={16} className="auth-input-icon" />
                    <input
                      type="tel"
                      required
                      placeholder="+91 98XXXXXXXX"
                      value={formData.phone}
                      onChange={(e) => setFormData({ ...formData, phone: e.target.value })}
                    />
                  </div>
                </div>

                <div className="auth-field">
                  <label className="auth-field-label">Home / Shop Taluka Location</label>
                  <div className="auth-input-wrap">
                    <MapPin size={16} className="auth-input-icon" />
                    <select
                      value={formData.taluka}
                      onChange={(e) => setFormData({ ...formData, taluka: e.target.value })}
                    >
                      {talukas.map((t) => (
                        <option key={t} value={t}>
                          {t} Taluka (Ratnagiri District)
                        </option>
                      ))}
                    </select>
                  </div>
                </div>
              </>
            )}

            {/* Inputs for Login */}
            {mode === 'login' && (
              <div className="auth-field">
                <label className="auth-field-label">Email Address or Mobile Number</label>
                <div className="auth-input-wrap">
                  {formData.email.includes('@') ? (
                    <Mail size={16} className="auth-input-icon" />
                  ) : (
                    <Phone size={16} className="auth-input-icon" />
                  )}
                  <input
                    type="text"
                    required
                    placeholder="e.g. yourname@gmail.com or 98XXXXXXXX"
                    value={formData.email}
                    onChange={(e) => setFormData({ ...formData, email: e.target.value })}
                  />
                </div>
              </div>
            )}

            {/* Password Field */}
            <div className="auth-field">
              <label className="auth-field-label">
                {mode === 'signup' ? 'Create Password (Min 6 characters)' : 'Password / PIN'}
              </label>
              <div className="auth-input-wrap">
                <Lock size={16} className="auth-input-icon" />
                <input
                  type="password"
                  required
                  placeholder="••••••••"
                  value={formData.password}
                  onChange={(e) => setFormData({ ...formData, password: e.target.value })}
                />
              </div>
            </div>

            <button type="submit" className="auth-submit-btn" disabled={loading}>
              {loading ? (
                mode === 'login' ? 'Signing in...' : 'Creating your safety account...'
              ) : (
                <>
                  <span>{mode === 'login' ? 'Sign In to Sahaay' : 'Register for Flood Protection'}</span>
                  <ArrowRight size={16} />
                </>
              )}
            </button>

            <div className="auth-footer-note">
              🛡️ Official emergency communication network backed by Ratnagiri District EOC.
            </div>
          </form>
        )}
      </div>
    </div>
  );
};
