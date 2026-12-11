import React, { useState } from 'react';
import {
  MapPin,
  Navigation,
  PhoneCall,
  Radio,
  AlertTriangle,
  Waves,
  Search,
  Shield,
  Home,
  Info,
  LogIn,
  UserPlus,
  User,
  LogOut,
  Layers,
  FileText,
  Store,
  Menu,
  X
} from 'lucide-react';

export const CitizenNav = ({
  activeTab,
  setActiveTab,
  talukas = [],
  selectedTaluka,
  onSelectTaluka,
  onDetectLocation,
  isLocating,
  onOpenSOS,
  currentUser,
  onOpenAuth,
  onLogout
}) => {
  const [isMobileMenuOpen, setIsMobileMenuOpen] = useState(false);

  const handleNavClick = (sectionId) => {
    setActiveTab('landing');
    setIsMobileMenuOpen(false);
    setTimeout(() => {
      const el = document.getElementById(sectionId);
      if (el) {
        el.scrollIntoView({ behavior: 'smooth' });
      } else {
        window.scrollTo({ top: 0, behavior: 'smooth' });
      }
    }, 50);
  };

  const handleOpenPortal = (tab = 'map') => {
    setActiveTab(tab);
    setIsMobileMenuOpen(false);
  };

  return (
    <header className="citizen-navbar">
      <div className="citizen-nav-inner">
        {/* Brand */}
        <div className="citizen-brand" onClick={() => handleNavClick('home')}>
          <div className="citizen-brand-logo">
            <Radio size={22} />
          </div>
          <div className="citizen-brand-text">
            <div className="brand-title-row">
              <h1 className="brand-main-title">SAHAAY</h1>
              <span className="brand-location-badge">RATNAGIRI</span>
            </div>
            <span className="brand-subtitle">Citizen Disaster Alert & Safety Portal</span>
          </div>
        </div>

        {/* Desktop Navigation Links */}
        <nav className="citizen-nav-tabs desktop-only">
          <button
            className={`citizen-nav-tab ${activeTab === 'landing' ? 'active' : ''}`}
            onClick={() => handleNavClick('home')}
            title="Go to Home Landing Page"
          >
            <Home size={15} />
            <span>Home</span>
          </button>

          <button
            className="citizen-nav-tab"
            onClick={() => handleNavClick('disaster-news')}
            title="Ratnagiri District Flood & Landslide Reports"
          >
            <FileText size={15} />
            <span>Disaster News</span>
          </button>

          <button
            className="citizen-nav-tab"
            onClick={() => handleNavClick('solution')}
            title="Why Sahaay Helps Shopkeepers & Residents"
          >
            <Store size={15} />
            <span>Shopkeeper & Resident Guide</span>
          </button>

          <button
            className="citizen-nav-tab"
            onClick={() => handleNavClick('about-us')}
            title="About Sahaay & Ratnagiri 9 Talukas"
          >
            <Info size={15} />
            <span>About Us</span>
          </button>

          {/* Live Portal Toggle */}
          <button
            className={`citizen-nav-tab live-portal-tab ${activeTab !== 'landing' ? 'active pulse-subtle' : ''}`}
            onClick={() => handleOpenPortal(activeTab === 'landing' ? 'map' : activeTab)}
            title="Launch Interactive Live Map, Risk Predictor & Shelters"
          >
            <Layers size={15} />
            <span>Live Safety Portal</span>
          </button>
        </nav>

        {/* Desktop Right Section */}
        <div className="citizen-nav-right desktop-only">
          {/* Emergency SOS Button */}
          <button className="citizen-sos-btn" onClick={onOpenSOS} title="Call Emergency SOS Dispatch">
            <PhoneCall size={14} />
            <span>SOS</span>
          </button>

          {/* Taluka Selector */}
          <select
            className="citizen-taluka-select"
            value={selectedTaluka}
            onChange={(e) => onSelectTaluka(e.target.value)}
            title="Select your Taluka region"
          >
            {talukas.map((t) => (
              <option key={t.name} value={t.name}>
                📍 {t.name}
              </option>
            ))}
          </select>

          {/* GPS Auto-locate */}
          <button
            className="citizen-gps-btn"
            onClick={onDetectLocation}
            disabled={isLocating}
            title="Auto-detect nearest taluka via GPS"
          >
            <Navigation size={13} className={isLocating ? 'spin' : ''} />
            <span>{isLocating ? '...' : 'GPS'}</span>
          </button>

          {/* Authentication Section */}
          {currentUser ? (
            <div className="citizen-user-pill">
              <div className="citizen-user-info">
                <User size={14} />
                <span className="user-name">{currentUser.name || 'Citizen'}</span>
                <span className="user-role-badge">
                  {currentUser.role === 'shopkeeper' ? 'Merchant' : 'Resident'}
                </span>
              </div>
              <button
                className="citizen-logout-btn"
                onClick={onLogout}
                title="Log out of Sahaay"
              >
                <LogOut size={13} />
              </button>
            </div>
          ) : (
            <div className="citizen-auth-buttons">
              <button
                className="citizen-login-btn"
                onClick={() => onOpenAuth('login')}
                title="Citizen & Merchant Login"
              >
                <LogIn size={13} />
                <span>Log In</span>
              </button>

              <button
                className="citizen-signup-btn"
                onClick={() => onOpenAuth('signup')}
                title="Register for Flood Warning SMS & WhatsApp"
              >
                <UserPlus size={13} />
                <span>Sign Up</span>
              </button>
            </div>
          )}

          {/* Authority Portal Link */}
          <a
            href="http://localhost:5174"
            target="_blank"
            rel="noopener noreferrer"
            className="portal-switch-badge switch-to-auth"
            title="Open District Authority Command Center (:5174)"
          >
            <Shield size={12} />
            <span>Authority</span>
          </a>
        </div>

        {/* Mobile Navbar Controls (Always visible on mobile & small tablets) */}
        <div className="citizen-nav-mobile-bar mobile-only">
          <button className="citizen-sos-btn mobile-sos" onClick={onOpenSOS} title="Emergency SOS">
            <PhoneCall size={14} />
            <span>SOS</span>
          </button>

          <button
            className="citizen-hamburger-btn"
            onClick={() => setIsMobileMenuOpen(!isMobileMenuOpen)}
            aria-label={isMobileMenuOpen ? 'Close Menu' : 'Open Menu'}
          >
            {isMobileMenuOpen ? <X size={22} /> : <Menu size={22} />}
          </button>
        </div>
      </div>

      {/* Mobile Drawer Menu */}
      {isMobileMenuOpen && (
        <div className="citizen-mobile-drawer">
          <div className="mobile-drawer-inner">
            {/* Quick Taluka & GPS Controls */}
            <div className="mobile-location-row">
              <div className="mobile-select-wrap">
                <select
                  className="mobile-taluka-select"
                  value={selectedTaluka}
                  onChange={(e) => {
                    onSelectTaluka(e.target.value);
                    setIsMobileMenuOpen(false);
                  }}
                >
                  {talukas.map((t) => (
                    <option key={t.name} value={t.name}>
                      📍 {t.name} Taluka
                    </option>
                  ))}
                </select>
              </div>

              <button
                className="mobile-gps-btn"
                onClick={() => {
                  onDetectLocation();
                  setIsMobileMenuOpen(false);
                }}
                disabled={isLocating}
              >
                <Navigation size={14} className={isLocating ? 'spin' : ''} />
                <span>GPS</span>
              </button>
            </div>

            {/* Navigation Links */}
            <nav className="mobile-nav-links">
              <button
                className={`mobile-nav-item ${activeTab === 'landing' ? 'active' : ''}`}
                onClick={() => handleNavClick('home')}
              >
                <Home size={18} />
                <span>Home</span>
              </button>

              <button
                className="mobile-nav-item"
                onClick={() => handleNavClick('disaster-news')}
              >
                <FileText size={18} />
                <span>Disaster News & Photos</span>
              </button>

              <button
                className="mobile-nav-item"
                onClick={() => handleNavClick('solution')}
              >
                <Store size={18} />
                <span>Shopkeeper & Resident Guide</span>
              </button>

              <button
                className="mobile-nav-item"
                onClick={() => handleNavClick('about-us')}
              >
                <Info size={18} />
                <span>About Us</span>
              </button>

              <button
                className="mobile-nav-item mobile-portal-cta"
                onClick={() => handleOpenPortal('map')}
              >
                <Layers size={18} />
                <span>Launch Live Safety Portal</span>
              </button>
            </nav>

            {/* Mobile Auth & User Profile */}
            <div className="mobile-drawer-auth">
              {currentUser ? (
                <div className="mobile-user-card">
                  <div className="mobile-user-details">
                    <User size={16} />
                    <strong>{currentUser.name}</strong>
                    <span className="mobile-user-badge">
                      {currentUser.role === 'shopkeeper' ? 'Shopkeeper' : 'Resident'}
                    </span>
                  </div>
                  <button
                    className="mobile-logout-btn"
                    onClick={() => {
                      onLogout();
                      setIsMobileMenuOpen(false);
                    }}
                  >
                    <LogOut size={14} />
                    <span>Log Out</span>
                  </button>
                </div>
              ) : (
                <div className="mobile-auth-grid">
                  <button
                    className="mobile-login-btn"
                    onClick={() => {
                      onOpenAuth('login');
                      setIsMobileMenuOpen(false);
                    }}
                  >
                    <LogIn size={15} />
                    <span>Log In</span>
                  </button>

                  <button
                    className="mobile-signup-btn"
                    onClick={() => {
                      onOpenAuth('signup');
                      setIsMobileMenuOpen(false);
                    }}
                  >
                    <UserPlus size={15} />
                    <span>Sign Up</span>
                  </button>
                </div>
              )}

              <a
                href="http://localhost:5174"
                target="_blank"
                rel="noopener noreferrer"
                className="mobile-authority-link"
              >
                <Shield size={14} />
                <span>Switch to Authority Command Center (:5174)</span>
              </a>
            </div>
          </div>
        </div>
      )}

      {/* Sub-bar for Live Portal tabs when user is in Portal Mode */}
      {activeTab !== 'landing' && (
        <div className="citizen-subnav">
          <div className="citizen-subnav-inner">
            <span className="subnav-label">LIVE PORTAL MODULES:</span>
            <div className="subnav-tabs">
              <button
                className={`subnav-tab ${activeTab === 'map' ? 'active' : ''}`}
                onClick={() => setActiveTab('map')}
              >
                <MapPin size={14} />
                <span>Live Map & Shelters</span>
              </button>
              <button
                className={`subnav-tab ${activeTab === 'alerts' ? 'active' : ''}`}
                onClick={() => setActiveTab('alerts')}
              >
                <AlertTriangle size={14} />
                <span>Advisories</span>
              </button>
              <button
                className={`subnav-tab ${activeTab === 'simulation' ? 'active' : ''}`}
                onClick={() => setActiveTab('simulation')}
              >
                <Waves size={14} />
                <span>Simulation</span>
              </button>
              <button
                className={`subnav-tab ${activeTab === 'lostfound' ? 'active' : ''}`}
                onClick={() => setActiveTab('lostfound')}
              >
                <Search size={14} />
                <span>Lost & Found</span>
              </button>
            </div>
            <button
              className="subnav-back-to-landing"
              onClick={() => handleNavClick('home')}
            >
              <Home size={13} />
              <span>Back to Home</span>
            </button>
          </div>
        </div>
      )}
    </header>
  );
};
