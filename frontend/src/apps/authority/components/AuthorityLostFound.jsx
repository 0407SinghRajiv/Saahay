import React, { useState } from 'react';
import {
  Search,
  UserCheck,
  MessageSquare,
  Phone,
  MapPin,
  Calendar,
  Eye,
  CheckCircle,
  RefreshCw,
  X,
  Tag
} from 'lucide-react';

import { useAuthority } from '../../../context/AuthorityContext';

const CATEGORIES = [
  'Document',
  'Mobile',
  'Wallet',
  'Bag',
  'Jewellery',
  'Vehicle',
  'Missing Person',
  'Pet',
  'Other'
];

export const AuthorityLostFound = ({
  items = [],
  onUpdateStatus,
  onRefresh
}) => {
  const { isDistrictAuthority, currentAuthority } = useAuthority();
  const [filterType, setFilterType] = useState('all');
  const [filterCategory, setCategoryFilter] = useState('all');
  const [filterStatus, setFilterStatus] = useState('all');
  const [searchQuery, setSearchQuery] = useState('');

  // Modals
  const [activeItem, setActiveItem] = useState(null); // Status update modal
  const [detailItem, setDetailItem] = useState(null); // Full detail inspector modal
  const [lightboxImage, setLightboxImage] = useState(null);

  // Form State for Status Update
  const [remarksInput, setRemarksInput] = useState('');
  const [statusInput, setStatusInput] = useState('RESOLVED');
  const [isUpdating, setIsUpdating] = useState(false);
  const [updateSuccess, setUpdateSuccess] = useState(false);

  const filteredItems = items.filter((item) => {
    // Type filter
    if (filterType !== 'all') {
      const itemType = (item.type || (item.category === 'missing_person' ? 'LOST' : 'FOUND')).toUpperCase();
      if (itemType !== filterType.toUpperCase()) return false;
    }

    // Category filter
    if (filterCategory !== 'all' && item.category !== filterCategory) return false;

    // Status filter
    if (filterStatus !== 'all') {
      const itemStatus = (item.status || 'OPEN').toUpperCase();
      if (itemStatus !== filterStatus.toUpperCase()) return false;
    }

    // Search query
    if (searchQuery) {
      const q = searchQuery.toLowerCase();
      return (
        item.title?.toLowerCase().includes(q) ||
        item.description?.toLowerCase().includes(q) ||
        item.location?.toLowerCase().includes(q) ||
        item.location_details?.toLowerCase().includes(q) ||
        item.contact_name?.toLowerCase().includes(q) ||
        item.contact_phone?.toLowerCase().includes(q) ||
        item.id?.toLowerCase().includes(q)
      );
    }
    return true;
  });

  const handleOpenStatusModal = (item) => {
    setActiveItem(item);
    setStatusInput(item.status || 'RESOLVED');
    setRemarksInput(item.remarks || '');
    setUpdateSuccess(false);
  };

  const handleSaveStatus = async (e) => {
    e.preventDefault();
    if (!activeItem) return;

    setIsUpdating(true);
    try {
      if (onUpdateStatus) {
        await onUpdateStatus(
          activeItem.id,
          statusInput,
          remarksInput,
          currentAuthority?.name || 'Authority Officer'
        );
      }
      setUpdateSuccess(true);
      setTimeout(() => {
        setActiveItem(null);
        setIsUpdating(false);
        setUpdateSuccess(false);
      }, 900);
    } catch (err) {
      console.error('Failed to update status:', err);
      alert('Failed to update status. Please try again.');
      setIsUpdating(false);
    }
  };

  return (
    <div className="auth-panel-card">
      {/* Header */}
      <div
        className="auth-panel-header"
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          flexWrap: 'wrap',
          gap: '0.75rem'
        }}
      >
        <div>
          <h2
            className="auth-panel-title"
            style={{ display: 'flex', alignItems: 'center', gap: '0.5rem' }}
          >
            <UserCheck color="#0284c7" size={24} />
            Community Lost, Found & Family Reconnect Desk
          </h2>
          <p style={{ fontSize: '0.8rem', color: '#64748b', marginTop: '0.2rem' }}>
            {isDistrictAuthority()
              ? 'District-wide repository for missing persons, separated minors, evacuated pets, and vital belongings.'
              : `Official jurisdiction registry for ${currentAuthority?.jurisdiction || 'your Taluka'}.`}
          </p>
        </div>

        {/* Filter Toolbar */}
        <div style={{ display: 'flex', gap: '0.5rem', flexWrap: 'wrap', alignItems: 'center' }}>
          {onRefresh && (
            <button
              onClick={onRefresh}
              title="Refresh records from Supabase"
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: '0.3rem',
                padding: '0.45rem 0.75rem',
                border: '1.5px solid #cbd5e1',
                borderRadius: '6px',
                background: '#ffffff',
                fontSize: '0.78rem',
                fontWeight: '700',
                color: '#475569',
                cursor: 'pointer'
              }}
            >
              <RefreshCw size={13} />
              <span>Refresh</span>
            </button>
          )}

          <div style={{ position: 'relative' }}>
            <input
              type="text"
              placeholder="Search by ID, name, item..."
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              style={{
                padding: '0.45rem 0.75rem',
                border: '1.5px solid #cbd5e1',
                borderRadius: '6px',
                fontSize: '0.8rem',
                minWidth: '190px'
              }}
            />
            {searchQuery && (
              <button
                onClick={() => setSearchQuery('')}
                style={{
                  position: 'absolute',
                  right: '6px',
                  top: '50%',
                  transform: 'translateY(-50%)',
                  background: 'transparent',
                  border: 'none',
                  cursor: 'pointer',
                  color: '#94a3b8'
                }}
              >
                ✕
              </button>
            )}
          </div>

          {/* Type Filter */}
          <select
            value={filterType}
            onChange={(e) => setFilterType(e.target.value)}
            style={{
              padding: '0.45rem 0.65rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '700',
              background: '#ffffff'
            }}
          >
            <option value="all">All Types</option>
            <option value="LOST">🔍 Lost Only</option>
            <option value="FOUND">✅ Found Only</option>
          </select>

          {/* Category Filter */}
          <select
            value={filterCategory}
            onChange={(e) => setCategoryFilter(e.target.value)}
            style={{
              padding: '0.45rem 0.65rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '700',
              background: '#ffffff'
            }}
          >
            <option value="all">All Categories</option>
            {CATEGORIES.map((cat) => (
              <option key={cat} value={cat}>
                {cat}
              </option>
            ))}
          </select>

          {/* Status Filter */}
          <select
            value={filterStatus}
            onChange={(e) => setFilterStatus(e.target.value)}
            style={{
              padding: '0.45rem 0.65rem',
              border: '1.5px solid #cbd5e1',
              borderRadius: '6px',
              fontSize: '0.8rem',
              fontWeight: '700',
              background: '#ffffff'
            }}
          >
            <option value="all">All Statuses</option>
            <option value="OPEN">OPEN</option>
            <option value="RESOLVED">RESOLVED</option>
            <option value="CLOSED">CLOSED</option>
          </select>
        </div>
      </div>

      {/* Grid of Complaints */}
      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fill, minmax(320px, 1fr))',
          gap: '1rem',
          marginTop: '1.25rem'
        }}
      >
        {filteredItems.length === 0 ? (
          <div
            style={{
              gridColumn: '1 / -1',
              padding: '2.5rem',
              textAlign: 'center',
              background: '#f8fafc',
              borderRadius: '8px',
              border: '1.5px dashed #cbd5e1'
            }}
          >
            <Search size={36} color="#94a3b8" style={{ margin: '0 auto 0.5rem auto' }} />
            <p style={{ fontWeight: '700', color: '#475569' }}>
              No complaints match the selected filters.
            </p>
            <p style={{ fontSize: '0.78rem', color: '#64748b', marginTop: '0.25rem' }}>
              All reports submitted by citizens to Supabase will automatically display here.
            </p>
          </div>
        ) : (
          filteredItems.map((item) => {
            const isLost = (item.type || 'LOST').toUpperCase() === 'LOST';
            const isResolved =
              item.status === 'RESOLVED' ||
              item.status === 'REUNITED' ||
              item.status === 'CLOSED';

            const photo = item.image_url || item.photo_url;
            const locationText = item.location || item.location_details || 'Unspecified';

            return (
              <div
                key={item.id}
                style={{
                  background: '#ffffff',
                  border: '1.5px solid #cbd5e1',
                  borderRadius: '8px',
                  padding: '1rem',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: '0.75rem',
                  boxShadow: '0 2px 4px rgba(0,0,0,0.03)',
                  borderLeft: `5px solid ${isLost ? '#ef4444' : '#10b981'}`
                }}
              >
                {/* Top Section with Thumbnail */}
                <div style={{ display: 'flex', gap: '0.75rem' }}>
                  {photo ? (
                    <img
                      src={photo}
                      alt={item.title}
                      onClick={() => setLightboxImage(photo)}
                      title="Click to enlarge"
                      style={{
                        width: '76px',
                        height: '76px',
                        borderRadius: '6px',
                        objectFit: 'cover',
                        border: '1px solid #e2e8f0',
                        flexShrink: 0,
                        cursor: 'pointer'
                      }}
                    />
                  ) : (
                    <div
                      style={{
                        width: '76px',
                        height: '76px',
                        borderRadius: '6px',
                        background: isLost ? '#fef2f2' : '#f0fdf4',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        flexShrink: 0,
                        border: '1px dashed #cbd5e1',
                        color: isLost ? '#ef4444' : '#10b981'
                      }}
                    >
                      <Tag size={24} />
                    </div>
                  )}

                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div
                      style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'flex-start',
                        gap: '0.4rem'
                      }}
                    >
                      <span
                        style={{
                          fontSize: '0.62rem',
                          fontFamily: 'var(--font-mono)',
                          fontWeight: '800',
                          background: isLost ? '#fee2e2' : '#dcfce7',
                          color: isLost ? '#b91c1c' : '#15803d',
                          padding: '0.15rem 0.4rem',
                          borderRadius: '4px'
                        }}
                      >
                        {item.type || 'REPORT'} • {item.taluka || 'RATG'}
                      </span>

                      <span
                        style={{
                          fontSize: '0.65rem',
                          fontWeight: '800',
                          padding: '0.15rem 0.45rem',
                          borderRadius: '4px',
                          background: isResolved ? '#dcfce7' : '#fef3c7',
                          color: isResolved ? '#166534' : '#92400e'
                        }}
                      >
                        {item.status || 'OPEN'}
                      </span>
                    </div>

                    <h4
                      style={{
                        fontSize: '0.92rem',
                        fontWeight: '800',
                        color: '#0f172a',
                        marginTop: '0.3rem',
                        overflow: 'hidden',
                        textOverflow: 'ellipsis',
                        whiteSpace: 'nowrap'
                      }}
                      title={item.title}
                    >
                      {item.title}
                    </h4>

                    <div style={{ fontSize: '0.7rem', color: '#64748b', marginTop: '0.1rem' }}>
                      Category: <strong>{item.category}</strong>
                    </div>
                  </div>
                </div>

                {/* Description Preview */}
                <p
                  style={{
                    fontSize: '0.78rem',
                    color: '#334155',
                    lineHeight: '1.4',
                    display: '-webkit-box',
                    WebkitLineClamp: 2,
                    WebkitBoxOrient: 'vertical',
                    overflow: 'hidden'
                  }}
                >
                  {item.description}
                </p>

                {/* Location & Contact Meta */}
                <div
                  style={{
                    fontSize: '0.72rem',
                    color: '#64748b',
                    background: '#f8fafc',
                    padding: '0.5rem',
                    borderRadius: '4px',
                    border: '1px solid #f1f5f9',
                    display: 'flex',
                    flexDirection: 'column',
                    gap: '0.2rem'
                  }}
                >
                  <div style={{ display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                    <MapPin size={12} color="#0284c7" />
                    <span>
                      <strong>Location:</strong> {locationText}
                    </span>
                  </div>

                  {item.incident_date && (
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                      <Calendar size={12} color="#64748b" />
                      <span>
                        <strong>Date:</strong> {item.incident_date}
                      </span>
                    </div>
                  )}

                  {item.contact_phone && (
                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.3rem' }}>
                      <Phone size={12} color="#16a34a" />
                      <span>
                        <strong>Contact:</strong> {item.contact_name ? `${item.contact_name} ` : ''}
                        ({item.contact_phone})
                      </span>
                    </div>
                  )}

                  {item.remarks && (
                    <div
                      style={{
                        display: 'flex',
                        alignItems: 'center',
                        gap: '0.3rem',
                        color: '#0284c7',
                        fontWeight: '700',
                        marginTop: '0.2rem'
                      }}
                    >
                      <MessageSquare size={12} />
                      <span>Remarks: {item.remarks}</span>
                    </div>
                  )}
                </div>

                {/* Card Actions */}
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    marginTop: 'auto',
                    paddingTop: '0.5rem',
                    borderTop: '1px solid #f1f5f9'
                  }}
                >
                  <button
                    onClick={() => setDetailItem(item)}
                    style={{
                      background: 'transparent',
                      color: '#475569',
                      border: '1px solid #cbd5e1',
                      borderRadius: '4px',
                      padding: '0.35rem 0.65rem',
                      fontSize: '0.72rem',
                      fontWeight: '700',
                      cursor: 'pointer',
                      display: 'inline-flex',
                      alignItems: 'center',
                      gap: '0.25rem'
                    }}
                  >
                    <Eye size={12} /> View Details
                  </button>

                  <button
                    onClick={() => handleOpenStatusModal(item)}
                    style={{
                      background: '#0284c7',
                      color: '#ffffff',
                      border: 'none',
                      borderRadius: '4px',
                      padding: '0.35rem 0.75rem',
                      fontSize: '0.72rem',
                      fontWeight: '700',
                      cursor: 'pointer'
                    }}
                  >
                    UPDATE STATUS
                  </button>
                </div>
              </div>
            );
          })
        )}
      </div>

      {/* FULL COMPLAINT DETAIL MODAL */}
      {detailItem && (
        <div className="modal-overlay" onClick={() => setDetailItem(null)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '580px' }}
          >
            <div className="modal-header">
              <div>
                <span
                  style={{
                    fontSize: '0.7rem',
                    fontFamily: 'var(--font-mono)',
                    fontWeight: '800',
                    background: detailItem.type === 'LOST' ? '#fee2e2' : '#dcfce7',
                    color: detailItem.type === 'LOST' ? '#b91c1c' : '#15803d',
                    padding: '0.15rem 0.45rem',
                    borderRadius: '4px'
                  }}
                >
                  {detailItem.type} NOTICE • {detailItem.status}
                </span>
                <h3
                  style={{
                    fontSize: '1.25rem',
                    fontWeight: '800',
                    color: '#0f172a',
                    marginTop: '0.25rem'
                  }}
                >
                  {detailItem.title}
                </h3>
              </div>
              <button className="modal-close-btn" onClick={() => setDetailItem(null)}>
                <X size={20} />
              </button>
            </div>

            {/* Photo preview in detail modal */}
            {(detailItem.image_url || detailItem.photo_url) && (
              <div
                style={{
                  marginBottom: '1rem',
                  borderRadius: '6px',
                  overflow: 'hidden',
                  maxHeight: '260px',
                  background: '#0f172a',
                  display: 'flex',
                  justifyContent: 'center',
                  alignItems: 'center'
                }}
              >
                <img
                  src={detailItem.image_url || detailItem.photo_url}
                  alt={detailItem.title}
                  onClick={() => setLightboxImage(detailItem.image_url || detailItem.photo_url)}
                  title="Click to enlarge"
                  style={{ maxHeight: '260px', maxWidth: '100%', objectFit: 'contain', cursor: 'pointer' }}
                />
              </div>
            )}

            <div style={{ display: 'flex', flexDirection: 'column', gap: '0.75rem', fontSize: '0.84rem' }}>
              <div>
                <strong style={{ color: '#475569' }}>Category:</strong> {detailItem.category}
              </div>

              <div>
                <strong style={{ color: '#475569' }}>Location:</strong>{' '}
                {detailItem.location || detailItem.location_details}
              </div>

              <div>
                <strong style={{ color: '#475569' }}>Incident Date:</strong>{' '}
                {detailItem.incident_date || 'N/A'}
              </div>

              <div>
                <strong style={{ color: '#475569' }}>Description:</strong>
                <p
                  style={{
                    background: '#f8fafc',
                    padding: '0.75rem',
                    borderRadius: '6px',
                    border: '1px solid #e2e8f0',
                    marginTop: '0.25rem',
                    color: '#1e293b',
                    lineHeight: '1.45'
                  }}
                >
                  {detailItem.description}
                </p>
              </div>

              {/* Citizen Contact Details */}
              <div
                style={{
                  background: '#eff6ff',
                  border: '1px solid #bfdbfe',
                  borderRadius: '6px',
                  padding: '0.75rem'
                }}
              >
                <div style={{ fontWeight: '700', color: '#1e40af', marginBottom: '0.25rem' }}>
                  Citizen Contact Details:
                </div>
                <div>Name: {detailItem.contact_name || 'Anonymous'}</div>
                <div>Phone: {detailItem.contact_phone || 'N/A'}</div>
                <div>Contact Preference: {detailItem.contact_preference || 'Phone Call'}</div>
              </div>

              {detailItem.remarks && (
                <div
                  style={{
                    background: '#f0fdf4',
                    border: '1px solid #bbf7d0',
                    borderRadius: '6px',
                    padding: '0.75rem'
                  }}
                >
                  <div style={{ fontWeight: '700', color: '#166534', marginBottom: '0.25rem' }}>
                    Official Authority Remarks:
                  </div>
                  <p style={{ margin: 0, color: '#14532d' }}>{detailItem.remarks}</p>
                </div>
              )}

              <div style={{ fontSize: '0.72rem', color: '#94a3b8', marginTop: '0.5rem' }}>
                Complaint UUID: <code>{detailItem.id}</code>
                <br />
                Reported at: {new Date(detailItem.created_at).toLocaleString()}
              </div>
            </div>

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem', marginTop: '1.25rem' }}>
              <button
                onClick={() => {
                  setDetailItem(null);
                  handleOpenStatusModal(detailItem);
                }}
                style={{
                  padding: '0.5rem 1rem',
                  background: '#0284c7',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  fontWeight: '700',
                  fontSize: '0.8rem',
                  cursor: 'pointer'
                }}
              >
                Update Status / Remarks
              </button>
            </div>
          </div>
        </div>
      )}

      {/* UPDATE STATUS MODAL */}
      {activeItem && (
        <div className="modal-overlay" onClick={() => !isUpdating && setActiveItem(null)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '460px' }}
          >
            <div className="modal-header">
              <h3 style={{ fontSize: '1.15rem', fontWeight: '800', color: '#0f172a' }}>
                Update Case Status
              </h3>
              {!isUpdating && (
                <button className="modal-close-btn" onClick={() => setActiveItem(null)}>
                  ✕
                </button>
              )}
            </div>

            <div style={{ fontSize: '0.78rem', color: '#64748b', marginBottom: '0.75rem' }}>
              Case: <strong>{activeItem.title}</strong> ({activeItem.id})
            </div>

            {updateSuccess ? (
              <div style={{ textAlign: 'center', padding: '1.5rem 1rem' }}>
                <CheckCircle color="#16a34a" size={40} style={{ margin: '0 auto 0.5rem auto' }} />
                <h4 style={{ fontSize: '1rem', fontWeight: '800', color: '#16a34a' }}>
                  Status Updated Successfully!
                </h4>
                <p style={{ fontSize: '0.78rem', color: '#64748b' }}>
                  Supabase database has been updated with the new official status.
                </p>
              </div>
            ) : (
              <form onSubmit={handleSaveStatus} style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem' }}>
                <div>
                  <label
                    style={{
                      fontSize: '0.75rem',
                      fontWeight: '700',
                      color: '#334155',
                      display: 'block',
                      marginBottom: '0.25rem'
                    }}
                  >
                    Official Status:
                  </label>
                  <select
                    value={statusInput}
                    onChange={(e) => setStatusInput(e.target.value)}
                    style={{
                      width: '100%',
                      padding: '0.5rem',
                      border: '1.5px solid #cbd5e1',
                      borderRadius: '6px',
                      fontSize: '0.85rem',
                      fontWeight: '700',
                      background: '#ffffff'
                    }}
                  >
                    <option value="OPEN">🟡 OPEN (Active Investigation)</option>
                    <option value="RESOLVED">🟢 RESOLVED (Item / Person Recovered)</option>
                    <option value="CLOSED">⚪ CLOSED (Case Concluded)</option>
                  </select>
                </div>

                <div>
                  <label
                    style={{
                      fontSize: '0.75rem',
                      fontWeight: '700',
                      color: '#334155',
                      display: 'block',
                      marginBottom: '0.25rem'
                    }}
                  >
                    Official Case Remarks / Custody Location:
                  </label>
                  <textarea
                    rows={3}
                    placeholder="e.g. Belonging safe at Chiplun Tehsil relief desk. Owner contacted."
                    value={remarksInput}
                    onChange={(e) => setRemarksInput(e.target.value)}
                    style={{
                      width: '100%',
                      padding: '0.5rem',
                      border: '1.5px solid #cbd5e1',
                      borderRadius: '6px',
                      fontSize: '0.82rem'
                    }}
                  />
                </div>

                <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.5rem' }}>
                  <button
                    type="button"
                    disabled={isUpdating}
                    onClick={() => setActiveItem(null)}
                    style={{
                      padding: '0.5rem 1rem',
                      background: '#f1f5f9',
                      border: '1px solid #cbd5e1',
                      borderRadius: '6px',
                      fontWeight: '700',
                      fontSize: '0.8rem',
                      cursor: 'pointer'
                    }}
                  >
                    Cancel
                  </button>

                  <button
                    type="submit"
                    disabled={isUpdating}
                    style={{
                      padding: '0.5rem 1.2rem',
                      background: isUpdating ? '#94a3b8' : '#0284c7',
                      color: '#ffffff',
                      border: 'none',
                      borderRadius: '6px',
                      fontWeight: '800',
                      fontSize: '0.8rem',
                      cursor: isUpdating ? 'not-allowed' : 'pointer'
                    }}
                  >
                    {isUpdating ? 'Saving...' : 'UPDATE CASE'}
                  </button>
                </div>
              </form>
            )}
          </div>
        </div>
      )}

      {/* LIGHTBOX MODAL */}
      {lightboxImage && (
        <div className="lf-lightbox-overlay" onClick={() => setLightboxImage(null)}>
          <div className="lf-lightbox-content" onClick={(e) => e.stopPropagation()}>
            <img src={lightboxImage} alt="Enlarged complaint view" className="lf-lightbox-img" />
            <button
              onClick={() => setLightboxImage(null)}
              style={{
                marginTop: '1rem',
                padding: '0.45rem 1.25rem',
                background: '#ffffff',
                color: '#0f172a',
                border: 'none',
                borderRadius: '6px',
                fontWeight: '700',
                cursor: 'pointer'
              }}
            >
              Close
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
