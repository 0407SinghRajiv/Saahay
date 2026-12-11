import React, { useState, useEffect, useMemo } from 'react';
import {
  Users,
  Search,
  Phone,
  MessageSquare,
  Building,
  MapPin,
  Calendar,
  Shield,
  Download,
  RefreshCw,
  UserCheck,
  Filter,
  ExternalLink,
  CheckCircle,
  AlertTriangle,
  Send,
  Mail
} from 'lucide-react';
import { fetchRegisteredCitizens } from '../../../services/supabaseClient';
import { useAuthority } from '../../../context/AuthorityContext';

export const CitizenDirectory = ({ talukas: propTalukas = [] }) => {
  const { isDistrictAuthority, isTalukaAuthority, currentAuthority } = useAuthority();
  const [citizens, setCitizens] = useState([]);
  const [loading, setLoading] = useState(true);
  const [searchQuery, setSearchQuery] = useState('');
  
  // Default taluka based on logged in authority's jurisdiction
  const initialTaluka = isTalukaAuthority() && currentAuthority?.talukaId
    ? currentAuthority.talukaId.charAt(0).toUpperCase() + currentAuthority.talukaId.slice(1).toLowerCase()
    : 'all';

  const [selectedTaluka, setSelectedTaluka] = useState(initialTaluka);
  const [selectedRole, setSelectedRole] = useState('all');
  const [lastRefreshed, setLastRefreshed] = useState(null);
  const [broadcastNotice, setBroadcastNotice] = useState(null);

  useEffect(() => {
    if (isTalukaAuthority() && currentAuthority?.talukaId) {
      const authTaluka = currentAuthority.talukaId.charAt(0).toUpperCase() + currentAuthority.talukaId.slice(1).toLowerCase();
      setSelectedTaluka(authTaluka);
    }
  }, [currentAuthority, isTalukaAuthority]);

  const talukas = propTalukas.length > 0
    ? propTalukas.map(t => t.name || t)
    : [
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

  const loadCitizens = async () => {
    setLoading(true);
    try {
      const liveList = await fetchRegisteredCitizens();
      setCitizens(liveList || []);
      setLastRefreshed(new Date());
    } catch (err) {
      console.error('Error fetching citizens in directory:', err);
      setCitizens([]);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadCitizens();
  }, []);

  // Filtered List
  const filteredCitizens = useMemo(() => {
    return citizens.filter((c) => {
      const matchTaluka = selectedTaluka === 'all' || c.taluka.toLowerCase() === selectedTaluka.toLowerCase();
      const matchRole = selectedRole === 'all' || c.role === selectedRole;
      const q = searchQuery.toLowerCase().trim();
      const matchSearch =
        !q ||
        c.name.toLowerCase().includes(q) ||
        c.phone.includes(q) ||
        (c.shopName && c.shopName.toLowerCase().includes(q)) ||
        c.taluka.toLowerCase().includes(q);
      return matchTaluka && matchRole && matchSearch;
    });
  }, [citizens, selectedTaluka, selectedRole, searchQuery]);

  // Telemetry Metrics
  const metrics = useMemo(() => {
    const total = citizens.length;
    const merchants = citizens.filter((c) => c.role === 'shopkeeper').length;
    const residents = citizens.filter((c) => c.role === 'resident').length;
    const highRiskTalukas = ['Chiplun', 'Khed', 'Sangameshwar'];
    const highRiskCount = citizens.filter((c) => highRiskTalukas.includes(c.taluka)).length;

    return { total, merchants, residents, highRiskCount };
  }, [citizens]);

  // Export to CSV
  const handleExportCSV = () => {
    const headers = ['Full Name', 'Email Address', 'Phone Number', 'Taluka', 'Profile Type', 'Shop / Business Details', 'Registration Date'];
    const rows = filteredCitizens.map((c) => [
      `"${c.name}"`,
      `"${c.email || 'N/A'}"`,
      `"${c.phone}"`,
      `"${c.taluka}"`,
      `"${c.role === 'shopkeeper' ? 'Merchant' : 'Resident'}"`,
      `"${c.shopName || 'N/A'}"`,
      `"${new Date(c.createdAt).toLocaleString()}"`
    ]);

    const csvContent = 'data:text/csv;charset=utf-8,' + [headers.join(','), ...rows.map((e) => e.join(','))].join('\n');
    const encodedUri = encodeURI(csvContent);
    const link = document.createElement('a');
    link.setAttribute('href', encodedUri);
    link.setAttribute('download', `sahaay_citizen_directory_${new Date().toISOString().slice(0, 10)}.csv`);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const handleSimulateBroadcast = (taluka) => {
    const count = filteredCitizens.length;
    setBroadcastNotice(`Emergency Flood Advisory dispatched to ${count} registered citizen(s) in ${taluka === 'all' ? 'All Talukas' : taluka} via WhatsApp/SMS.`);
    setTimeout(() => setBroadcastNotice(null), 5000);
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '1.25rem' }}>
      {/* Header Banner */}
      <div
        style={{
          background: '#ffffff',
          border: '2px solid #0f172a',
          borderRadius: '8px',
          padding: '1.25rem 1.5rem',
          boxShadow: '4px 4px 0px rgba(15,23,42,0.1)',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '1rem'
        }}
      >
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '0.5rem', marginBottom: '0.25rem' }}>
            <span
              style={{
                fontSize: '0.68rem',
                fontFamily: 'var(--font-mono)',
                color: '#0284c7',
                fontWeight: '800',
                background: '#e0f2fe',
                padding: '0.15rem 0.5rem',
                borderRadius: '4px',
                border: '1px solid #bae6fd'
              }}
            >
              SUPABASE CLOUD USER DIRECTORY
            </span>
            <span style={{ fontSize: '0.72rem', color: '#64748b', fontWeight: '600' }}>
              • {metrics.total} Registered Citizens & Merchants
            </span>
          </div>
          <h2 style={{ fontSize: '1.4rem', fontWeight: '900', color: '#0f172a', margin: 0 }}>
            CITIZEN & MERCHANT EMERGENCY DIRECTORY
          </h2>
          <p style={{ fontSize: '0.82rem', color: '#475569', margin: '0.25rem 0 0 0' }}>
            Official communication roster for emergency broadcasts, early evacuation advisories, and flood defense coordination.
          </p>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
          <button
            onClick={loadCitizens}
            disabled={loading}
            style={{
              background: '#ffffff',
              border: '1.5px solid #cbd5e1',
              color: '#334155',
              padding: '0.5rem 0.85rem',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '700',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.4rem'
            }}
            title="Refresh list from Supabase"
          >
            <RefreshCw size={14} className={loading ? 'spin' : ''} />
            <span>Refresh</span>
          </button>

          <button
            onClick={handleExportCSV}
            style={{
              background: '#0f172a',
              border: '1.5px solid #0f172a',
              color: '#ffffff',
              padding: '0.5rem 0.85rem',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '700',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.4rem'
            }}
            title="Download CSV for offline roster"
          >
            <Download size={14} />
            <span>Export CSV</span>
          </button>
        </div>
      </div>

      {/* Broadcast Toast Notification */}
      {broadcastNotice && (
        <div
          style={{
            background: '#ecfdf5',
            border: '1.5px solid #10b981',
            borderRadius: '6px',
            padding: '0.75rem 1.25rem',
            color: '#065f46',
            fontSize: '0.85rem',
            fontWeight: '700',
            display: 'flex',
            alignItems: 'center',
            gap: '0.6rem'
          }}
        >
          <CheckCircle size={18} color="#059669" />
          <span>{broadcastNotice}</span>
        </div>
      )}

      {/* KPI Cards Strip */}
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '1rem' }}>
        <div style={{ background: '#ffffff', border: '1.5px solid #0f172a', borderRadius: '8px', padding: '1rem', boxShadow: '2px 2px 0px rgba(15,23,42,0.08)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '800', textTransform: 'uppercase' }}>TOTAL SUBSCRIBERS</div>
          <div style={{ fontSize: '1.75rem', fontWeight: '900', color: '#0f172a', marginTop: '0.2rem' }}>{metrics.total}</div>
          <div style={{ fontSize: '0.72rem', color: '#16a34a', fontWeight: '700', marginTop: '0.2rem' }}>✓ SMS & WhatsApp Enabled</div>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #0f172a', borderRadius: '8px', padding: '1rem', boxShadow: '2px 2px 0px rgba(15,23,42,0.08)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '800', textTransform: 'uppercase' }}>PROTECTED MERCHANTS</div>
          <div style={{ fontSize: '1.75rem', fontWeight: '900', color: '#d97706', marginTop: '0.2rem' }}>{metrics.merchants}</div>
          <div style={{ fontSize: '0.72rem', color: '#64748b', fontWeight: '600', marginTop: '0.2rem' }}>Bazar Peth & Commercial Centers</div>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #0f172a', borderRadius: '8px', padding: '1rem', boxShadow: '2px 2px 0px rgba(15,23,42,0.08)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '800', textTransform: 'uppercase' }}>RESIDENTIAL FAMILIES</div>
          <div style={{ fontSize: '1.75rem', fontWeight: '900', color: '#0284c7', marginTop: '0.2rem' }}>{metrics.residents}</div>
          <div style={{ fontSize: '0.72rem', color: '#64748b', fontWeight: '600', marginTop: '0.2rem' }}>Direct Shelter Notification Hub</div>
        </div>

        <div style={{ background: '#ffffff', border: '1.5px solid #0f172a', borderRadius: '8px', padding: '1rem', boxShadow: '2px 2px 0px rgba(15,23,42,0.08)' }}>
          <div style={{ fontSize: '0.7rem', color: '#64748b', fontWeight: '800', textTransform: 'uppercase' }}>HIGH-RISK BASIN CITIZENS</div>
          <div style={{ fontSize: '1.75rem', fontWeight: '900', color: '#dc2626', marginTop: '0.2rem' }}>{metrics.highRiskCount}</div>
          <div style={{ fontSize: '0.72rem', color: '#dc2626', fontWeight: '700', marginTop: '0.2rem' }}>Chiplun, Khed & Sangameshwar</div>
        </div>
      </div>

      {/* Filter and Search Controls */}
      <div
        style={{
          background: '#ffffff',
          border: '1.5px solid #cbd5e1',
          borderRadius: '8px',
          padding: '1rem',
          display: 'flex',
          gap: '0.75rem',
          flexWrap: 'wrap',
          alignItems: 'center',
          justifyContent: 'space-between'
        }}
      >
        <div style={{ display: 'flex', gap: '0.75rem', flexWrap: 'wrap', flex: 1, minWidth: '280px' }}>
          {/* Search Box */}
          <div style={{ position: 'relative', flex: 1, minWidth: '220px' }}>
            <Search size={15} style={{ position: 'absolute', left: '10px', top: '50%', transform: 'translateY(-50%)', color: '#94a3b8' }} />
            <input
              type="text"
              placeholder="Search by name, phone (+91), shop name, or taluka..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              style={{
                width: '100%',
                padding: '0.5rem 0.75rem 0.5rem 2.2rem',
                border: '1.5px solid #cbd5e1',
                borderRadius: '6px',
                fontSize: '0.82rem',
                outline: 'none',
                boxSizing: 'border-box'
              }}
            />
          </div>

          {/* Taluka Filter */}
          <select
            value={selectedTaluka}
            onChange={(e) => setSelectedTaluka(e.target.value)}
            style={{
              padding: '0.5rem 0.75rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              fontSize: '0.82rem',
              fontWeight: '700',
              color: '#334155',
              background: '#f8fafc',
              cursor: 'pointer'
            }}
          >
            <option value="all">All 9 Talukas</option>
            {talukas.map((t) => (
              <option key={t} value={t}>
                📍 {t} Taluka
              </option>
            ))}
          </select>

          {/* Role Filter */}
          <select
            value={selectedRole}
            onChange={(e) => setSelectedRole(e.target.value)}
            style={{
              padding: '0.5rem 0.75rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              fontSize: '0.82rem',
              fontWeight: '700',
              color: '#334155',
              background: '#f8fafc',
              cursor: 'pointer'
            }}
          >
            <option value="all">All Profile Types</option>
            <option value="resident">Residents / Families</option>
            <option value="shopkeeper">Shopkeepers / Merchants</option>
            <option value="volunteer">Emergency Volunteers</option>
          </select>
        </div>

        <div>
          <button
            onClick={() => handleSimulateBroadcast(selectedTaluka)}
            style={{
              background: '#dc2626',
              border: 'none',
              color: '#ffffff',
              padding: '0.55rem 1rem',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '800',
              cursor: 'pointer',
              display: 'flex',
              alignItems: 'center',
              gap: '0.4rem',
              boxShadow: '0 2px 4px rgba(220,38,38,0.2)'
            }}
          >
            <Send size={14} />
            <span>Broadcast Alert to Filtered ({filteredCitizens.length})</span>
          </button>
        </div>
      </div>

      {/* Citizens Table */}
      <div
        style={{
          background: '#ffffff',
          border: '2px solid #0f172a',
          borderRadius: '8px',
          overflow: 'hidden',
          boxShadow: '4px 4px 0px rgba(15,23,42,0.1)'
        }}
      >
        <div style={{ overflowX: 'auto' }}>
          <table style={{ width: '100%', borderCollapse: 'collapse', textAlign: 'left', fontSize: '0.82rem' }}>
            <thead>
              <tr style={{ background: '#0f172a', color: '#ffffff', fontFamily: 'var(--font-mono)', fontSize: '0.72rem', textTransform: 'uppercase', letterSpacing: '0.05em' }}>
                <th style={{ padding: '0.85rem 1rem' }}>Citizen / Contact</th>
                <th style={{ padding: '0.85rem 1rem' }}>Mobile Number</th>
                <th style={{ padding: '0.85rem 1rem' }}>Taluka Sector</th>
                <th style={{ padding: '0.85rem 1rem' }}>Profile Type</th>
                <th style={{ padding: '0.85rem 1rem' }}>Commercial / Shop Name</th>
                <th style={{ padding: '0.85rem 1rem' }}>Registered At</th>
                <th style={{ padding: '0.85rem 1rem', textAlign: 'center' }}>Emergency Action</th>
              </tr>
            </thead>
            <tbody>
              {filteredCitizens.length === 0 ? (
                <tr>
                  <td colSpan={7} style={{ padding: '3rem 1rem', textAlign: 'center', color: '#64748b' }}>
                    <Users size={36} style={{ margin: '0 auto 0.5rem auto', opacity: 0.4 }} />
                    <p style={{ fontWeight: '700', fontSize: '0.95rem', margin: 0 }}>No registered citizens found matching your criteria</p>
                    <p style={{ fontSize: '0.78rem', margin: '0.25rem 0 0 0' }}>Try clearing filters or search parameters</p>
                  </td>
                </tr>
              ) : (
                filteredCitizens.map((citizen, idx) => {
                  const cleanPhoneDigits = (citizen.phone || '').replace(/\D/g, '');
                  const waNumber = cleanPhoneDigits.length === 10 ? `91${cleanPhoneDigits}` : cleanPhoneDigits;
                  const waMessage = encodeURIComponent(
                    `Namaskar ${citizen.name}, this is an official advisory from Ratnagiri District Disaster Cell (Sahaay Portal) regarding weather and water levels in ${citizen.taluka} Taluka.`
                  );

                  return (
                    <tr
                      key={citizen.id || idx}
                      style={{
                        borderBottom: '1px solid #e2e8f0',
                        background: idx % 2 === 0 ? '#ffffff' : '#f8fafc',
                        transition: 'background 0.15s ease'
                      }}
                    >
                      {/* Name & Avatar */}
                      <td style={{ padding: '0.85rem 1rem' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.6rem' }}>
                          <div
                            style={{
                              width: '32px',
                              height: '32px',
                              borderRadius: '50%',
                              background: citizen.role === 'shopkeeper' ? '#fef3c7' : '#e0f2fe',
                              color: citizen.role === 'shopkeeper' ? '#92400e' : '#0369a1',
                              display: 'flex',
                              alignItems: 'center',
                              justifyContent: 'center',
                              fontWeight: '800',
                              fontSize: '0.78rem',
                              border: `1.5px solid ${citizen.role === 'shopkeeper' ? '#fde68a' : '#bae6fd'}`
                            }}
                          >
                            {citizen.name ? citizen.name.charAt(0).toUpperCase() : 'C'}
                          </div>
                          <div>
                            <div style={{ fontWeight: '800', color: '#0f172a' }}>{citizen.name}</div>
                            {citizen.email && (
                              <div style={{ fontSize: '0.72rem', color: '#475569', display: 'flex', alignItems: 'center', gap: '0.25rem', marginTop: '0.1rem' }}>
                                <Mail size={11} color="#0284c7" />
                                <span>{citizen.email}</span>
                              </div>
                            )}
                          </div>
                        </div>
                      </td>

                      {/* Phone Number */}
                      <td style={{ padding: '0.85rem 1rem', fontFamily: 'var(--font-mono)', fontWeight: '700', color: '#0f172a' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
                          <Phone size={13} color="#0284c7" />
                          <span>{citizen.phone || 'N/A'}</span>
                        </div>
                      </td>

                      {/* Taluka */}
                      <td style={{ padding: '0.85rem 1rem' }}>
                        <span
                          style={{
                            background: '#f1f5f9',
                            border: '1px solid #cbd5e1',
                            color: '#1e293b',
                            padding: '0.2rem 0.5rem',
                            borderRadius: '4px',
                            fontWeight: '700',
                            fontSize: '0.75rem',
                            display: 'inline-flex',
                            alignItems: 'center',
                            gap: '0.25rem'
                          }}
                        >
                          <MapPin size={11} color="#64748b" />
                          {citizen.taluka}
                        </span>
                      </td>

                      {/* Role */}
                      <td style={{ padding: '0.85rem 1rem' }}>
                        <span
                          style={{
                            background: citizen.role === 'shopkeeper' ? '#fffbeb' : (citizen.role === 'volunteer' ? '#ecfdf5' : '#f0f9ff'),
                            border: `1px solid ${citizen.role === 'shopkeeper' ? '#fde68a' : (citizen.role === 'volunteer' ? '#a7f3d0' : '#bae6fd')}`,
                            color: citizen.role === 'shopkeeper' ? '#92400e' : (citizen.role === 'volunteer' ? '#065f46' : '#0369a1'),
                            padding: '0.2rem 0.5rem',
                            borderRadius: '4px',
                            fontWeight: '800',
                            fontSize: '0.72rem',
                            textTransform: 'uppercase'
                          }}
                        >
                          {citizen.role === 'shopkeeper' ? 'Merchant' : (citizen.role === 'volunteer' ? 'Volunteer' : 'Resident')}
                        </span>
                      </td>

                      {/* Shop Name */}
                      <td style={{ padding: '0.85rem 1rem', color: citizen.shopName ? '#0f172a' : '#94a3b8', fontWeight: citizen.shopName ? '600' : '400' }}>
                        {citizen.shopName ? (
                          <div style={{ display: 'flex', alignItems: 'center', gap: '0.35rem' }}>
                            <Building size={13} color="#d97706" style={{ flexShrink: 0 }} />
                            <span>{citizen.shopName}</span>
                          </div>
                        ) : (
                          '—'
                        )}
                      </td>

                      {/* Created At */}
                      <td style={{ padding: '0.85rem 1rem', color: '#64748b', fontSize: '0.75rem', fontFamily: 'var(--font-mono)' }}>
                        {citizen.createdAt ? new Date(citizen.createdAt).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' }) : 'Live'}
                      </td>

                      {/* Actions */}
                      <td style={{ padding: '0.85rem 1rem', textAlign: 'center' }}>
                        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '0.4rem' }}>
                          {/* Direct Call Link */}
                          <a
                            href={`tel:${citizen.phone}`}
                            style={{
                              background: '#f0fdf4',
                              border: '1px solid #86efac',
                              color: '#15803d',
                              padding: '0.35rem 0.55rem',
                              borderRadius: '4px',
                              display: 'inline-flex',
                              alignItems: 'center',
                              gap: '0.25rem',
                              fontSize: '0.72rem',
                              fontWeight: '700',
                              textDecoration: 'none'
                            }}
                            title={`Call ${citizen.name}`}
                          >
                            <Phone size={12} />
                            <span>Call</span>
                          </a>

                          {/* WhatsApp Link */}
                          {waNumber && (
                            <a
                              href={`https://wa.me/${waNumber}?text=${waMessage}`}
                              target="_blank"
                              rel="noopener noreferrer"
                              style={{
                                background: '#25D366',
                                border: '1px solid #1ebe5d',
                                color: '#ffffff',
                                padding: '0.35rem 0.55rem',
                                borderRadius: '4px',
                                display: 'inline-flex',
                                alignItems: 'center',
                                gap: '0.25rem',
                                fontSize: '0.72rem',
                                fontWeight: '700',
                                textDecoration: 'none'
                              }}
                              title={`Send WhatsApp Advisory to ${citizen.name}`}
                            >
                              <MessageSquare size={12} />
                              <span>WhatsApp</span>
                            </a>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
