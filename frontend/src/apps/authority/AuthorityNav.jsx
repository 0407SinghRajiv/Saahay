import React, { useState, useEffect, useRef } from 'react';
import {
  Shield, Activity, AlertOctagon, Users, UserCheck, Camera, Waves,
  BarChart3, ShieldCheck, Home, ShieldAlert, LogOut, ChevronDown
} from 'lucide-react';
import { useAuthority } from '../../context/AuthorityContext';

export const AuthorityNav = ({
  activeTab,
  setActiveTab,
  pendingAlertCount = 0,
  pendingSOSCount = 0
}) => {
  const { currentAuthority, logoutAuthority, isDistrictAuthority } = useAuthority();
  const [openDropdown, setOpenDropdown] = useState(null);
  const navRef = useRef(null);

  // Close dropdown on outside click or Escape key
  useEffect(() => {
    const handleOutsideClick = (e) => {
      if (navRef.current && !navRef.current.contains(e.target)) {
        setOpenDropdown(null);
      }
    };
    const handleKeyDown = (e) => {
      if (e.key === 'Escape') setOpenDropdown(null);
    };

    document.addEventListener('mousedown', handleOutsideClick);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('mousedown', handleOutsideClick);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, []);

  const NAV_GROUPS = [
    {
      id: 'overview',
      label: isDistrictAuthority() ? 'District Command' : 'Tactical Map',
      icon: <Activity size={14} />,
      directTab: 'map',
      items: []
    },
    {
      id: 'incident',
      label: 'Incident Response',
      icon: <AlertOctagon size={14} />,
      badgeCount: pendingAlertCount + pendingSOSCount,
      childIds: ['alerts', 'sos', 'damage'],
      items: [
        {
          id: 'alerts',
          label: 'Early Warnings Queue',
          icon: <AlertOctagon size={14} />,
          badge: pendingAlertCount,
          desc: 'Quarantined AI predictions awaiting officer verification'
        },
        {
          id: 'sos',
          label: 'Citizen SOS Beacons',
          icon: <ShieldAlert size={14} />,
          badge: pendingSOSCount,
          desc: 'Active citizen distress signals and force dispatch'
        },
        {
          id: 'damage',
          label: 'Damage Photo Audit',
          icon: <Camera size={14} />,
          desc: 'Field verification of citizen damage evidence'
        }
      ]
    },
    {
      id: 'relief',
      label: 'Relief & Shelters',
      icon: <Home size={14} />,
      childIds: ['safeplaces', 'resources', 'lostfound', 'citizens'],
      items: [
        {
          id: 'safeplaces',
          label: 'Safe Places & Shelters',
          icon: <Home size={14} />,
          desc: 'Manage designated safe camps & real-time capacity'
        },
        {
          id: 'resources',
          label: isDistrictAuthority() ? 'Resource Command' : 'Rescue Resources',
          icon: <Users size={14} />,
          desc: 'Mobilize NDRF, SDRF, and civil defense rescue units'
        },
        {
          id: 'lostfound',
          label: 'Community Lost & Found',
          icon: <UserCheck size={14} />,
          desc: 'Verify and reconnect missing persons and found items'
        },
        {
          id: 'citizens',
          label: 'Citizen Directory',
          icon: <Users size={14} />,
          desc: 'Registered residents and market shopkeepers in taluka'
        }
      ]
    },
    {
      id: 'intelligence',
      label: 'Intelligence & Analytics',
      icon: <BarChart3 size={14} />,
      childIds: ['river', 'simulation', 'analytics'],
      items: [
        {
          id: 'river',
          label: 'Copernicus River Telemetry',
          icon: <Waves size={14} />,
          desc: 'GloFAS upstream discharge & 7-day river hydrographs'
        },
        {
          id: 'simulation',
          label: 'What-If Hydro Simulation',
          icon: <Waves size={14} />,
          desc: 'Multi-timestep flood inundation spread modeling'
        },
        {
          id: 'analytics',
          label: 'AI Model Analytics',
          icon: <BarChart3 size={14} />,
          desc: 'Forecast accuracy curves and telemetry validation'
        }
      ]
    }
  ];

  return (
    <header className="authority-navbar">
      <div className="authority-nav-inner">
        {/* Brand & Active Authority Scope */}
        <div className="authority-brand" onClick={() => setActiveTab('map')} style={{ cursor: 'pointer' }}>
          <div className="authority-shield-logo" style={{ background: isDistrictAuthority() ? '#dc2626' : '#0284c7' }}>
            <Shield size={24} />
          </div>
          <div className="authority-brand-text">
            <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem', flexWrap: 'wrap' }}>
              <h1 style={{ fontSize: '1.05rem', margin: 0, fontWeight: '800' }}>
                {isDistrictAuthority()
                  ? 'RATNAGIRI DISTRICT EMERGENCY OPERATIONS CENTER'
                  : `${(currentAuthority.talukaId || 'Taluka').toUpperCase()} TALUKA EMERGENCY OPERATIONS`}
              </h1>
              <span
                style={{
                  fontSize: '0.62rem',
                  fontWeight: '800',
                  padding: '0.15rem 0.45rem',
                  borderRadius: '4px',
                  background: isDistrictAuthority() ? '#fee2e2' : '#e0f2fe',
                  color: isDistrictAuthority() ? '#991b1b' : '#0369a1',
                  border: `1px solid ${isDistrictAuthority() ? '#fca5a5' : '#bae6fd'}`
                }}
              >
                {isDistrictAuthority() ? 'DISTRICT HQ' : 'TALUKA COMMAND'}
              </span>
            </div>
            <span style={{ fontSize: '0.72rem', color: '#64748b' }}>
              {currentAuthority.name} — {currentAuthority.designation}
            </span>
          </div>
        </div>

        {/* Grouped Tactical Navigation Controls (Prevents multi-row header wrapping) */}
        <nav ref={navRef} style={{ display: 'flex', alignItems: 'center', gap: '0.35rem', background: '#f1f5f9', padding: '0.25rem', borderRadius: '8px', border: '1px solid #cbd5e1' }} aria-label="Authority Operations Navigation">
          {NAV_GROUPS.map((group) => {
            if (group.directTab) {
              const isActive = activeTab === group.directTab;
              return (
                <button
                  key={group.id}
                  onClick={() => {
                    setActiveTab(group.directTab);
                    setOpenDropdown(null);
                  }}
                  className={`auth-nav-tab ${isActive ? 'active' : ''}`}
                  style={{
                    background: isActive ? '#ffffff' : 'transparent',
                    color: isActive ? '#0284c7' : '#475569',
                    border: 'none',
                    boxShadow: isActive ? '0 2px 4px rgba(0,0,0,0.06)' : 'none',
                    padding: '0.45rem 0.85rem',
                    borderRadius: '6px',
                    fontSize: '0.78rem',
                    fontWeight: '700',
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    gap: '0.35rem',
                    transition: 'all 0.15s ease'
                  }}
                >
                  {group.icon}
                  <span>{group.label}</span>
                </button>
              );
            }

            const isChildActive = (group.childIds || []).includes(activeTab);
            const isOpen = openDropdown === group.id;
            const activeChild = group.items.find(item => item.id === activeTab);

            return (
              <div key={group.id} style={{ position: 'relative' }}>
                <button
                  onClick={() => setOpenDropdown(isOpen ? null : group.id)}
                  aria-expanded={isOpen}
                  aria-haspopup="true"
                  style={{
                    background: isChildActive ? '#ffffff' : 'transparent',
                    color: isChildActive ? (group.id === 'incident' ? '#dc2626' : '#0284c7') : '#475569',
                    border: isChildActive ? '1px solid #cbd5e1' : '1px solid transparent',
                    boxShadow: isChildActive ? '0 2px 4px rgba(0,0,0,0.06)' : 'none',
                    padding: '0.45rem 0.85rem',
                    borderRadius: '6px',
                    fontSize: '0.78rem',
                    fontWeight: '700',
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    gap: '0.4rem',
                    transition: 'all 0.15s ease'
                  }}
                >
                  {group.icon}
                  <span>{activeChild ? `${group.label}: ${activeChild.label}` : group.label}</span>
                  {group.badgeCount > 0 && (
                    <span
                      style={{
                        background: '#dc2626',
                        color: '#ffffff',
                        fontSize: '0.65rem',
                        fontWeight: '800',
                        padding: '0.1rem 0.4rem',
                        borderRadius: '10px'
                      }}
                    >
                      {group.badgeCount}
                    </span>
                  )}
                  <ChevronDown size={13} style={{ transform: isOpen ? 'rotate(180deg)' : 'none', transition: 'transform 0.15s' }} />
                </button>

                {/* Dropdown Menu */}
                {isOpen && (
                  <div
                    style={{
                      position: 'absolute',
                      top: 'calc(100% + 6px)',
                      left: 0,
                      background: '#ffffff',
                      border: '1px solid #cbd5e1',
                      borderRadius: '8px',
                      boxShadow: '0 8px 24px rgba(15,23,42,0.12)',
                      minWidth: '260px',
                      zIndex: 1050,
                      overflow: 'hidden',
                      padding: '0.4rem'
                    }}
                  >
                    <div style={{ fontSize: '0.68rem', fontWeight: '800', color: '#94a3b8', textTransform: 'uppercase', padding: '0.4rem 0.6rem 0.2rem' }}>
                      {group.label} Modules
                    </div>
                    {group.items.map((item) => {
                      const isItemActive = activeTab === item.id;
                      return (
                        <button
                          key={item.id}
                          onClick={() => {
                            setActiveTab(item.id);
                            setOpenDropdown(null);
                          }}
                          style={{
                            width: '100%',
                            textAlign: 'left',
                            background: isItemActive ? '#f0f9ff' : 'transparent',
                            border: 'none',
                            borderRadius: '6px',
                            padding: '0.55rem 0.75rem',
                            cursor: 'pointer',
                            display: 'flex',
                            alignItems: 'flex-start',
                            gap: '0.6rem',
                            transition: 'background 0.1s'
                          }}
                        >
                          <div style={{ color: isItemActive ? '#0284c7' : '#64748b', marginTop: '0.15rem' }}>
                            {item.icon}
                          </div>
                          <div style={{ flex: 1 }}>
                            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: '0.5rem' }}>
                              <span style={{ fontSize: '0.8rem', fontWeight: isItemActive ? '800' : '600', color: isItemActive ? '#0284c7' : '#0f172a' }}>
                                {item.label}
                              </span>
                              {item.badge > 0 && (
                                <span
                                  style={{
                                    background: '#dc2626',
                                    color: '#ffffff',
                                    fontSize: '0.65rem',
                                    fontWeight: '800',
                                    padding: '0.1rem 0.4rem',
                                    borderRadius: '10px'
                                  }}
                                >
                                  {item.badge}
                                </span>
                              )}
                            </div>
                            <span style={{ fontSize: '0.7rem', color: '#64748b', display: 'block', marginTop: '0.1rem', lineHeight: '1.3' }}>
                              {item.desc}
                            </span>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          })}
        </nav>

        {/* Right Actions: Authenticated Officer Info & Logout */}
        <div style={{ display: 'flex', alignItems: 'center', gap: '0.75rem' }}>
          {currentAuthority?.email && (
            <div style={{
              display: 'flex',
              alignItems: 'center',
              gap: '0.35rem',
              background: '#f8fafc',
              border: '1px solid #cbd5e1',
              padding: '0.35rem 0.65rem',
              borderRadius: '6px',
              fontSize: '0.72rem',
              color: '#475569',
              fontWeight: '600'
            }}>
              <ShieldCheck size={14} color="#059669" />
              <span>{currentAuthority.email}</span>
            </div>
          )}

          <button
            onClick={logoutAuthority}
            style={{
              background: '#fef2f2',
              border: '1.5px solid #ef4444',
              color: '#dc2626',
              borderRadius: '6px',
              padding: '0.45rem 0.75rem',
              fontSize: '0.75rem',
              fontWeight: '800',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.35rem',
              boxShadow: '2px 2px 0px rgba(220,38,38,0.1)'
            }}
            title="Sign out of the Authority Command Center"
          >
            <LogOut size={14} color="#dc2626" />
            <span>LOGOUT</span>
          </button>
        </div>
      </div>
    </header>
  );
};
