import React, { useState, useEffect, useCallback, useRef } from 'react';
import {
  Search,
  PlusCircle,
  MapPin,
  Phone,
  Clock,
  Calendar,
  CheckCircle,
  AlertCircle,
  X,
  Trash2,
  UploadCloud,
  Eye,
  User,
  Tag,
  Check,
  Lock
} from 'lucide-react';
import {
  fetchLostFoundReports,
  createLostFoundReport,
  deleteLostFoundReport,
  validateImageFile
} from '../../../services/lostFoundService';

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

export const LostAndFoundNearby = ({
  currentTaluka = 'Chiplun',
  userLocation: _userLocation = null,
  currentUser = null,
  onOpenAuth = null
}) => {
  const [reports, setReports] = useState([]);
  const [loading, setLoading] = useState(true);

  const [fetchError, setFetchError] = useState(null);

  // Active view tab: 'all' (Community view) or 'my' (My Reports view)
  const [activeTab, setActiveTab] = useState('all');

  // Filters
  const [typeFilter, setTypeFilter] = useState('all'); // 'all' | 'LOST' | 'FOUND'
  const [categoryFilter, setCategoryFilter] = useState('all');
  const [statusFilter, setStatusFilter] = useState('all'); // 'all' | 'OPEN' | 'RESOLVED' | 'CLOSED'
  const [searchQuery, setSearchQuery] = useState('');

  // Post Modal & Submission State
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [submitSuccess, setSubmitSuccess] = useState(false);
  const [formError, setFormError] = useState('');

  // Delete Confirmation Modal State
  const [itemToDelete, setItemToDelete] = useState(null);
  const [deleting, setDeleting] = useState(false);
  const [toastMessage, setToastMessage] = useState(null);

  // Lightbox Image Preview Modal
  const [lightboxImage, setLightboxImage] = useState(null);

  // Form input state
  const fileInputRef = useRef(null);
  const [imageFile, setImageFile] = useState(null);
  const [imagePreview, setImagePreview] = useState(null);
  const [fileError, setFileError] = useState('');

  const [formData, setFormData] = useState({
    type: 'LOST',
    title: '',
    category: 'Mobile',
    location: '',
    incident_date: new Date().toISOString().split('T')[0],
    description: '',
    contact_name: currentUser?.name || '',
    contact_phone: currentUser?.phone || '',
    contact_preference: 'Phone Call',
    taluka: currentTaluka
  });

  // Sync user info into form defaults when user changes
  useEffect(() => {
    if (currentUser) {
      setFormData((prev) => ({
        ...prev,
        contact_name: prev.contact_name || currentUser.name || '',
        contact_phone: prev.contact_phone || currentUser.phone || '',
        taluka: prev.taluka || currentUser.taluka || currentTaluka
      }));
    }
  }, [currentUser, currentTaluka]);

  // Toast auto-dismiss
  useEffect(() => {
    if (toastMessage) {
      const timer = setTimeout(() => setToastMessage(null), 4000);
      return () => clearTimeout(timer);
    }
  }, [toastMessage]);

  // Load reports from real Supabase database
  const loadReports = useCallback(async () => {
    try {
      setLoading(true);
      setFetchError(null);
      const data = await fetchLostFoundReports({
        taluka: currentTaluka !== 'all' ? currentTaluka : '',
        category: categoryFilter !== 'all' ? categoryFilter : '',
        status: statusFilter !== 'all' ? statusFilter : '',
        type: typeFilter !== 'all' ? typeFilter : '',
        search: searchQuery
      });
      setReports(data || []);
    } catch (err) {
      console.error('Failed to load Lost & Found records from Supabase:', err);
      setFetchError(
        'Unable to load live records from Supabase. Ensure table "lost_found" is created in Supabase.'
      );
      setReports([]);
    } finally {
      setLoading(false);
    }
  }, [currentTaluka, categoryFilter, statusFilter, typeFilter, searchQuery]);

  useEffect(() => {
    loadReports();
  }, [loadReports]);

  // Filtered reports for "Community Reports" vs "My Reports"
  const communityReports = reports;
  const myReports = currentUser
    ? reports.filter((item) => item.user_id === currentUser.id)
    : [];

  const displayList = activeTab === 'my' ? myReports : communityReports;

  // Handle Photo selection & client-side validation
  const handleFileChange = (e) => {
    const file = e.target.files?.[0];
    setFileError('');
    if (!file) {
      setImageFile(null);
      setImagePreview(null);
      return;
    }

    const validation = validateImageFile(file);
    if (!validation.valid) {
      setFileError(validation.error);
      setImageFile(null);
      setImagePreview(null);
      if (fileInputRef.current) fileInputRef.current.value = '';
      return;
    }

    setImageFile(file);
    const reader = new FileReader();
    reader.onload = () => {
      setImagePreview(reader.result);
    };
    reader.readAsDataURL(file);
  };

  const removeSelectedImage = () => {
    setImageFile(null);
    setImagePreview(null);
    setFileError('');
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  // Open Post Form Modal (checks authentication first)
  const handleOpenReportModal = () => {
    if (!currentUser) {
      if (onOpenAuth) {
        onOpenAuth();
      } else {
        alert('Please log in as a Citizen to submit a Lost & Found report.');
      }
      return;
    }
    setFormError('');
    setIsModalOpen(true);
  };

  // Handle Form Submission
  const handleSubmit = async (e) => {
    e.preventDefault();
    setFormError('');

    if (!currentUser?.id) {
      setFormError('Authentication session expired. Please sign in again.');
      return;
    }

    if (!formData.title.trim()) {
      setFormError('Please enter a title or item name.');
      return;
    }
    if (!formData.location.trim()) {
      setFormError('Please specify the location or area.');
      return;
    }
    if (!formData.description.trim()) {
      setFormError('Please provide a description.');
      return;
    }
    if (!formData.contact_phone.trim()) {
      setFormError('Please provide a valid contact phone number.');
      return;
    }

    setSubmitting(true);

    try {
      await createLostFoundReport(
        {
          ...formData,
          taluka: formData.taluka || currentTaluka
        },
        imageFile,
        currentUser
      );

      setSubmitSuccess(true);
      setToastMessage('Lost & Found report published successfully!');

      setTimeout(() => {
        setIsModalOpen(false);
        setSubmitSuccess(false);
        // Reset form
        setFormData({
          type: 'LOST',
          title: '',
          category: 'Mobile',
          location: '',
          incident_date: new Date().toISOString().split('T')[0],
          description: '',
          contact_name: currentUser?.name || '',
          contact_phone: currentUser?.phone || '',
          contact_preference: 'Phone Call',
          taluka: currentTaluka
        });
        removeSelectedImage();
        loadReports();
      }, 1000);
    } catch (err) {
      console.error('Submission error:', err);
      setFormError(err.message || 'Failed to submit complaint. Please try again.');
    } finally {
      setSubmitting(false);
    }
  };

  // Handle Record Deletion (Citizen deletes own complaint)
  const confirmDelete = async () => {
    if (!itemToDelete || !currentUser?.id) return;

    // Strict ownership verification
    if (itemToDelete.user_id !== currentUser.id) {
      alert('Security violation: You can only delete your own complaints.');
      setItemToDelete(null);
      return;
    }

    setDeleting(true);
    try {
      await deleteLostFoundReport(itemToDelete.id, itemToDelete.image_path, currentUser.id);
      setToastMessage('Report and associated photo deleted successfully.');
      setItemToDelete(null);
      loadReports();
    } catch (err) {
      console.error('Delete error:', err);
      alert(err.message || 'Failed to delete complaint. Please try again.');
    } finally {
      setDeleting(false);
    }
  };

  return (
    <section className="lost-found-section" id="lost-found">
      {/* Toast Notification */}
      {toastMessage && (
        <div
          style={{
            position: 'fixed',
            bottom: '24px',
            right: '24px',
            zIndex: 9999,
            background: '#0f172a',
            color: '#ffffff',
            padding: '0.85rem 1.25rem',
            borderRadius: '8px',
            boxShadow: '0 10px 25px -5px rgba(0,0,0,0.4)',
            display: 'flex',
            alignItems: 'center',
            gap: '0.6rem',
            fontSize: '0.88rem',
            fontWeight: '600',
            borderLeft: '4px solid #10b981'
          }}
        >
          <CheckCircle size={18} color="#10b981" />
          <span>{toastMessage}</span>
          <button
            onClick={() => setToastMessage(null)}
            style={{
              background: 'transparent',
              border: 'none',
              color: '#94a3b8',
              cursor: 'pointer',
              marginLeft: '0.5rem'
            }}
          >
            <X size={16} />
          </button>
        </div>
      )}

      {/* Section Header */}
      <div className="section-header-row">
        <div className="section-title-group">
          <h2>
            <Search color="#4f46e5" size={24} /> Nearby Community Lost & Found
          </h2>
          <p>
            Report, search, and recover lost belongings, documents, pets, and missing individuals in{' '}
            <strong>{currentTaluka}</strong>.
          </p>
        </div>

        <button className="post-report-btn" onClick={handleOpenReportModal}>
          <PlusCircle size={17} />
          <span>+ Report Lost / Found</span>
        </button>
      </div>

      {/* View Switcher: Community Feed vs My Reports */}
      <div className="lf-nav-tabs">
        <button
          className={`lf-nav-tab ${activeTab === 'all' ? 'active' : ''}`}
          onClick={() => setActiveTab('all')}
        >
          <span>All Community Reports</span>
          <span className="lf-tab-count">{communityReports.length}</span>
        </button>

        <button
          className={`lf-nav-tab ${activeTab === 'my' ? 'active' : ''}`}
          onClick={() => {
            if (!currentUser) {
              if (onOpenAuth) onOpenAuth();
              else alert('Please sign in to view your reports.');
              return;
            }
            setActiveTab('my');
          }}
        >
          {currentUser ? (
            <User size={15} />
          ) : (
            <Lock size={14} color="#94a3b8" />
          )}
          <span>My Reports</span>
          {currentUser && <span className="lf-tab-count">{myReports.length}</span>}
        </button>
      </div>

      {/* Filter and Search Controls */}
      <div className="lost-found-controls">
        {/* Search */}
        <div className="search-input-box">
          <Search size={16} color="#94a3b8" />
          <input
            type="text"
            placeholder="Search by title, description, location, or category..."
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
          />
          {searchQuery && (
            <button
              onClick={() => setSearchQuery('')}
              style={{ background: 'transparent', border: 'none', cursor: 'pointer', color: '#94a3b8' }}
            >
              <X size={14} />
            </button>
          )}
        </div>

        {/* Type Filter Pills */}
        <div className="category-filter-pills">
          <button
            className={`filter-pill ${typeFilter === 'all' ? 'active' : ''}`}
            onClick={() => setTypeFilter('all')}
          >
            All Types
          </button>
          <button
            className={`filter-pill ${typeFilter === 'LOST' ? 'active' : ''}`}
            onClick={() => setTypeFilter('LOST')}
            style={typeFilter === 'LOST' ? { background: '#ef4444', borderColor: '#ef4444' } : {}}
          >
            🔍 Lost
          </button>
          <button
            className={`filter-pill ${typeFilter === 'FOUND' ? 'active' : ''}`}
            onClick={() => setTypeFilter('FOUND')}
            style={typeFilter === 'FOUND' ? { background: '#10b981', borderColor: '#10b981' } : {}}
          >
            ✅ Found
          </button>
        </div>

        {/* Category Dropdown */}
        <select
          value={categoryFilter}
          onChange={(e) => setCategoryFilter(e.target.value)}
          style={{
            padding: '0.45rem 0.75rem',
            borderRadius: '6px',
            border: '1.5px solid #cbd5e1',
            fontSize: '0.8rem',
            fontWeight: '600',
            background: '#ffffff',
            color: '#334155'
          }}
        >
          <option value="all">All Categories</option>
          {CATEGORIES.map((cat) => (
            <option key={cat} value={cat}>
              {cat}
            </option>
          ))}
        </select>

        {/* Status Dropdown */}
        <select
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
          style={{
            padding: '0.45rem 0.75rem',
            borderRadius: '6px',
            border: '1.5px solid #cbd5e1',
            fontSize: '0.8rem',
            fontWeight: '600',
            background: '#ffffff',
            color: '#334155'
          }}
        >
          <option value="all">All Statuses</option>
          <option value="OPEN">🟡 OPEN</option>
          <option value="RESOLVED">🟢 RESOLVED</option>
          <option value="CLOSED">⚪ CLOSED</option>
        </select>
      </div>

      {/* Fetch Error Notice */}
      {fetchError && (
        <div
          style={{
            padding: '0.75rem 1rem',
            background: '#fef2f2',
            border: '1px solid #fecaca',
            borderRadius: '6px',
            color: '#b91c1c',
            fontSize: '0.85rem',
            marginBottom: '1rem',
            display: 'flex',
            alignItems: 'center',
            gap: '0.5rem'
          }}
        >
          <AlertCircle size={16} />
          <span>{fetchError}</span>
        </div>
      )}

      {/* Loading Skeleton */}
      {loading ? (
        <div style={{ padding: '3rem 1rem', textAlign: 'center' }}>
          <div
            style={{
              width: '36px',
              height: '36px',
              border: '3px solid #e2e8f0',
              borderTopColor: '#6366f1',
              borderRadius: '50%',
              animation: 'spin 0.8s linear infinite',
              margin: '0 auto 1rem auto'
            }}
          />
          <p style={{ color: '#64748b', fontSize: '0.85rem' }}>Loading verified Supabase records...</p>
        </div>
      ) : displayList.length === 0 ? (
        /* Empty State */
        <div
          style={{
            textAlign: 'center',
            padding: '3.5rem 1.5rem',
            background: '#f8fafc',
            borderRadius: '8px',
            border: '1.5px dashed #cbd5e1'
          }}
        >
          <Search size={40} color="#94a3b8" style={{ margin: '0 auto 0.75rem auto' }} />
          <h3 style={{ fontSize: '1.05rem', fontWeight: '700', color: '#334155' }}>
            {activeTab === 'my'
              ? 'You have not submitted any Lost & Found reports yet.'
              : 'No Lost & Found reports match your current filters.'}
          </h3>
          <p style={{ fontSize: '0.82rem', color: '#64748b', marginTop: '0.3rem', maxWidth: '420px', margin: '0.3rem auto 1.25rem auto' }}>
            {activeTab === 'my'
              ? 'Click the button below to report an item or person you have lost or found.'
              : 'Try clearing the search query or selecting "All Categories" to view more records.'}
          </p>

          <div style={{ display: 'flex', gap: '0.6rem', justifyContent: 'center' }}>
            {(categoryFilter !== 'all' || typeFilter !== 'all' || statusFilter !== 'all' || searchQuery) && (
              <button
                onClick={() => {
                  setCategoryFilter('all');
                  setTypeFilter('all');
                  setStatusFilter('all');
                  setSearchQuery('');
                }}
                style={{
                  background: '#e0f2fe',
                  color: '#0369a1',
                  border: 'none',
                  padding: '0.45rem 0.9rem',
                  borderRadius: '6px',
                  fontWeight: '700',
                  fontSize: '0.8rem',
                  cursor: 'pointer'
                }}
              >
                Reset Filters
              </button>
            )}

            <button
              onClick={handleOpenReportModal}
              style={{
                background: '#4f46e5',
                color: '#ffffff',
                border: 'none',
                padding: '0.45rem 1rem',
                borderRadius: '6px',
                fontWeight: '700',
                fontSize: '0.8rem',
                cursor: 'pointer'
              }}
            >
              + Create New Report
            </button>
          </div>
        </div>
      ) : (
        /* Real Data Card Grid */
        <div className="lost-found-grid">
          {displayList.map((item) => {
            const isLost = item.type === 'LOST';
            const isOwner = currentUser?.id && item.user_id === currentUser.id;

            return (
              <div key={item.id} className="lost-card">
                {/* Image Section */}
                <div style={{ position: 'relative' }}>
                  {item.image_url ? (
                    <img
                      src={item.image_url}
                      alt={item.title}
                      className="lost-card-img"
                      onClick={() => setLightboxImage(item.image_url)}
                      style={{ cursor: 'pointer' }}
                      title="Click to view full photo"
                      onError={(e) => {
                        e.target.style.display = 'none';
                      }}
                    />
                  ) : (
                    <div
                      style={{
                        height: '140px',
                        background: isLost ? '#fff1f2' : '#f0fdf4',
                        display: 'flex',
                        flexDirection: 'column',
                        alignItems: 'center',
                        justifyContent: 'center',
                        gap: '0.4rem',
                        color: isLost ? '#f43f5e' : '#10b981'
                      }}
                    >
                      <Tag size={32} />
                      <span style={{ fontSize: '0.75rem', fontWeight: '700' }}>
                        {isLost ? 'LOST REPORT' : 'FOUND NOTICE'}
                      </span>
                    </div>
                  )}

                  {/* Quick photo zoom badge if photo exists */}
                  {item.image_url && (
                    <button
                      onClick={() => setLightboxImage(item.image_url)}
                      title="Enlarge Photo"
                      style={{
                        position: 'absolute',
                        bottom: '8px',
                        right: '8px',
                        background: 'rgba(15, 23, 42, 0.75)',
                        color: '#ffffff',
                        border: 'none',
                        borderRadius: '4px',
                        padding: '0.2rem 0.4rem',
                        fontSize: '0.65rem',
                        display: 'flex',
                        alignItems: 'center',
                        gap: '0.25rem',
                        cursor: 'pointer'
                      }}
                    >
                      <Eye size={12} /> View
                    </button>
                  )}
                </div>

                {/* Card Body */}
                <div className="lost-card-body">
                  <div className="lost-card-badge-row">
                    <span className={isLost ? 'badge-type-lost' : 'badge-type-found'}>
                      {item.type}
                    </span>

                    <span
                      className={
                        item.status === 'RESOLVED'
                          ? 'badge-status-resolved'
                          : item.status === 'CLOSED'
                          ? 'badge-status-closed'
                          : 'badge-status-open'
                      }
                    >
                      {item.status}
                    </span>

                    <span className="badge-category">{item.category}</span>
                  </div>

                  <h3 className="lost-card-title">{item.title}</h3>

                  <div className="lost-card-location">
                    <MapPin size={13} color="#64748b" />
                    <span>{item.location}</span>
                  </div>

                  <div
                    style={{
                      display: 'flex',
                      alignItems: 'center',
                      gap: '0.3rem',
                      fontSize: '0.72rem',
                      color: '#64748b'
                    }}
                  >
                    <Calendar size={12} />
                    <span>
                      Incident Date: <strong>{item.incident_date}</strong>
                    </span>
                  </div>

                  <p className="lost-card-desc">{item.description}</p>

                  {/* Official remarks if authority provided any */}
                  {item.remarks && (
                    <div
                      style={{
                        fontSize: '0.72rem',
                        background: '#f8fafc',
                        padding: '0.4rem 0.6rem',
                        borderRadius: '4px',
                        border: '1px solid #e2e8f0',
                        color: '#0369a1'
                      }}
                    >
                      <strong>Authority Note:</strong> {item.remarks}
                    </div>
                  )}

                  {/* Card Footer */}
                  <div className="lost-card-footer">
                    <div style={{ fontSize: '0.72rem', color: '#64748b' }}>
                      {item.contact_name && (
                        <div>
                          Reported by: <strong>{item.contact_name}</strong>
                        </div>
                      )}
                      <div style={{ display: 'flex', alignItems: 'center', gap: '0.25rem', marginTop: '0.15rem' }}>
                        <Clock size={11} />{' '}
                        {new Date(item.created_at).toLocaleDateString([], {
                          month: 'short',
                          day: 'numeric'
                        })}
                      </div>
                    </div>

                    <div style={{ display: 'flex', alignItems: 'center', gap: '0.4rem' }}>
                      {/* Delete button: strictly available ONLY to the complaint owner */}
                      {isOwner && (
                        <button
                          className="lost-card-delete-btn"
                          title="Delete your complaint"
                          onClick={() => setItemToDelete(item)}
                        >
                          <Trash2 size={13} />
                          <span>Delete</span>
                        </button>
                      )}

                      {/* Contact button */}
                      {item.contact_phone && (
                        <a href={`tel:${item.contact_phone}`} className="contact-btn">
                          <Phone size={12} /> Contact
                        </a>
                      )}
                    </div>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* CREATE COMPLAINT MODAL */}
      {isModalOpen && (
        <div className="modal-overlay" onClick={() => !submitting && setIsModalOpen(false)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '560px' }}
          >
            <div className="modal-header">
              <div>
                <h3
                  style={{
                    fontFamily: 'var(--font-heading)',
                    fontSize: '1.25rem',
                    fontWeight: '800',
                    color: '#0f172a'
                  }}
                >
                  Report Lost / Found Item or Person
                </h3>
                <p style={{ fontSize: '0.78rem', color: '#64748b', marginTop: '0.15rem' }}>
                  Submissions are stored securely in Supabase and broadcasted across {currentTaluka}.
                </p>
              </div>

              {!submitting && (
                <button className="modal-close-btn" onClick={() => setIsModalOpen(false)}>
                  <X size={20} />
                </button>
              )}
            </div>

            {submitSuccess ? (
              <div style={{ textAlign: 'center', padding: '2rem 1rem' }}>
                <CheckCircle color="#16a34a" size={48} style={{ margin: '0 auto 0.75rem auto' }} />
                <h4 style={{ fontSize: '1.15rem', fontWeight: '800', color: '#16a34a' }}>
                  Complaint Published Successfully!
                </h4>
                <p style={{ fontSize: '0.84rem', color: '#64748b', marginTop: '0.3rem' }}>
                  Your record is now live in Supabase. Nearby citizens and emergency rescue teams can view it.
                </p>
              </div>
            ) : (
              <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '0.85rem' }}>
                {formError && (
                  <div
                    style={{
                      padding: '0.65rem 0.85rem',
                      background: '#fef2f2',
                      border: '1px solid #fecaca',
                      borderRadius: '6px',
                      color: '#b91c1c',
                      fontSize: '0.82rem',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '0.4rem'
                    }}
                  >
                    <AlertCircle size={15} />
                    <span>{formError}</span>
                  </div>
                )}

                {/* 1. Type Toggle: LOST / FOUND */}
                <div>
                  <label
                    style={{
                      fontSize: '0.78rem',
                      fontWeight: '700',
                      color: '#334155',
                      display: 'block',
                      marginBottom: '0.3rem'
                    }}
                  >
                    Report Type *
                  </label>
                  <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0.5rem' }}>
                    <button
                      type="button"
                      onClick={() => setFormData({ ...formData, type: 'LOST' })}
                      style={{
                        padding: '0.6rem',
                        borderRadius: '6px',
                        fontWeight: '800',
                        fontSize: '0.85rem',
                        cursor: 'pointer',
                        border: '2px solid',
                        borderColor: formData.type === 'LOST' ? '#ef4444' : '#cbd5e1',
                        background: formData.type === 'LOST' ? '#fee2e2' : '#ffffff',
                        color: formData.type === 'LOST' ? '#b91c1c' : '#475569',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        gap: '0.4rem'
                      }}
                    >
                      {formData.type === 'LOST' && <Check size={16} />}
                      🔍 I LOST Something
                    </button>

                    <button
                      type="button"
                      onClick={() => setFormData({ ...formData, type: 'FOUND' })}
                      style={{
                        padding: '0.6rem',
                        borderRadius: '6px',
                        fontWeight: '800',
                        fontSize: '0.85rem',
                        cursor: 'pointer',
                        border: '2px solid',
                        borderColor: formData.type === 'FOUND' ? '#10b981' : '#cbd5e1',
                        background: formData.type === 'FOUND' ? '#dcfce7' : '#ffffff',
                        color: formData.type === 'FOUND' ? '#15803d' : '#475569',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        gap: '0.4rem'
                      }}
                    >
                      {formData.type === 'FOUND' && <Check size={16} />}
                      ✅ I FOUND Something
                    </button>
                  </div>
                </div>

                {/* 2. Title & Category */}
                <div style={{ display: 'grid', gridTemplateColumns: '2fr 1fr', gap: '0.75rem' }}>
                  <div>
                    <label
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#334155',
                        display: 'block',
                        marginBottom: '0.25rem'
                      }}
                    >
                      Title / Item Name *
                    </label>
                    <input
                      type="text"
                      required
                      placeholder="e.g., Black Leather Wallet, Golden Retriever..."
                      value={formData.title}
                      onChange={(e) => setFormData({ ...formData, title: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.5rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.85rem'
                      }}
                    />
                  </div>

                  <div>
                    <label
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#334155',
                        display: 'block',
                        marginBottom: '0.25rem'
                      }}
                    >
                      Category *
                    </label>
                    <select
                      value={formData.category}
                      onChange={(e) => setFormData({ ...formData, category: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.5rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.85rem',
                        background: '#ffffff'
                      }}
                    >
                      {CATEGORIES.map((cat) => (
                        <option key={cat} value={cat}>
                          {cat}
                        </option>
                      ))}
                    </select>
                  </div>
                </div>

                {/* 3. Location & Incident Date */}
                <div style={{ display: 'grid', gridTemplateColumns: '2fr 1fr', gap: '0.75rem' }}>
                  <div>
                    <label
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#334155',
                        display: 'block',
                        marginBottom: '0.25rem'
                      }}
                    >
                      Location / Incident Spot in {currentTaluka} *
                    </label>
                    <input
                      type="text"
                      required
                      placeholder="e.g., Panvel Station / Market Bridge"
                      value={formData.location}
                      onChange={(e) => setFormData({ ...formData, location: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.5rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.85rem'
                      }}
                    />
                  </div>

                  <div>
                    <label
                      style={{
                        fontSize: '0.78rem',
                        fontWeight: '700',
                        color: '#334155',
                        display: 'block',
                        marginBottom: '0.25rem'
                      }}
                    >
                      Incident Date *
                    </label>
                    <input
                      type="date"
                      required
                      value={formData.incident_date}
                      onChange={(e) => setFormData({ ...formData, incident_date: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.5rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.85rem'
                      }}
                    />
                  </div>
                </div>

                {/* 4. Description */}
                <div>
                  <label
                    style={{
                      fontSize: '0.78rem',
                      fontWeight: '700',
                      color: '#334155',
                      display: 'block',
                      marginBottom: '0.25rem'
                    }}
                  >
                    Complete Description & Identifying Marks *
                  </label>
                  <textarea
                    required
                    rows={3}
                    placeholder="Provide serial numbers, distinctive scratch marks, brand, clothing, colors, contents..."
                    value={formData.description}
                    onChange={(e) => setFormData({ ...formData, description: e.target.value })}
                    style={{
                      width: '100%',
                      padding: '0.5rem',
                      borderRadius: '6px',
                      border: '1.5px solid #cbd5e1',
                      fontSize: '0.85rem'
                    }}
                  />
                </div>

                {/* 5. Contact Information */}
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 1fr', gap: '0.5rem' }}>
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
                      Contact Name
                    </label>
                    <input
                      type="text"
                      placeholder="e.g. Ramesh"
                      value={formData.contact_name}
                      onChange={(e) => setFormData({ ...formData, contact_name: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.45rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.8rem'
                      }}
                    />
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
                      Phone Number *
                    </label>
                    <input
                      type="tel"
                      required
                      placeholder="+91 98234 56789"
                      value={formData.contact_phone}
                      onChange={(e) => setFormData({ ...formData, contact_phone: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.45rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.8rem'
                      }}
                    />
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
                      Contact Mode
                    </label>
                    <select
                      value={formData.contact_preference}
                      onChange={(e) => setFormData({ ...formData, contact_preference: e.target.value })}
                      style={{
                        width: '100%',
                        padding: '0.45rem',
                        borderRadius: '6px',
                        border: '1.5px solid #cbd5e1',
                        fontSize: '0.8rem',
                        background: '#ffffff'
                      }}
                    >
                      <option value="Phone Call">Phone Call</option>
                      <option value="WhatsApp">WhatsApp</option>
                      <option value="SMS">SMS</option>
                    </select>
                  </div>
                </div>

                {/* 6. Photo Upload to Supabase Storage */}
                <div>
                  <label
                    style={{
                      fontSize: '0.78rem',
                      fontWeight: '700',
                      color: '#334155',
                      display: 'block',
                      marginBottom: '0.25rem'
                    }}
                  >
                    Upload Photo (JPG, PNG, WebP — max 5 MB)
                  </label>

                  <input
                    type="file"
                    ref={fileInputRef}
                    accept="image/jpeg,image/png,image/webp,image/jpg"
                    style={{ display: 'none' }}
                    onChange={handleFileChange}
                  />

                  {imagePreview ? (
                    <div className="lf-upload-preview-container">
                      <img src={imagePreview} alt="Upload preview" className="lf-upload-preview-img" />
                      <button
                        type="button"
                        className="lf-remove-img-btn"
                        onClick={removeSelectedImage}
                        title="Remove photo"
                      >
                        <X size={16} />
                      </button>
                    </div>
                  ) : (
                    <div className="lf-upload-zone" onClick={() => fileInputRef.current?.click()}>
                      <UploadCloud size={28} color="#6366f1" style={{ margin: '0 auto 0.4rem auto' }} />
                      <p style={{ fontSize: '0.82rem', fontWeight: '700', color: '#334155' }}>
                        Click to select a photo of the item or person
                      </p>
                      <p style={{ fontSize: '0.72rem', color: '#94a3b8', marginTop: '0.15rem' }}>
                        JPG, PNG, or WebP up to 5 MB
                      </p>
                    </div>
                  )}

                  {fileError && (
                    <p style={{ color: '#dc2626', fontSize: '0.75rem', marginTop: '0.3rem' }}>
                      {fileError}
                    </p>
                  )}
                </div>

                {/* 7. Modal Actions */}
                <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '0.6rem', marginTop: '0.75rem' }}>
                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() => setIsModalOpen(false)}
                    style={{
                      padding: '0.5rem 1rem',
                      background: '#f1f5f9',
                      border: '1px solid #cbd5e1',
                      borderRadius: '6px',
                      cursor: 'pointer',
                      fontWeight: '600',
                      fontSize: '0.85rem'
                    }}
                  >
                    Cancel
                  </button>

                  <button
                    type="submit"
                    disabled={submitting}
                    style={{
                      padding: '0.55rem 1.4rem',
                      background: submitting ? '#94a3b8' : '#4f46e5',
                      color: '#ffffff',
                      border: 'none',
                      borderRadius: '6px',
                      cursor: submitting ? 'not-allowed' : 'pointer',
                      fontWeight: '800',
                      fontSize: '0.85rem',
                      display: 'flex',
                      alignItems: 'center',
                      gap: '0.4rem'
                    }}
                  >
                    {submitting ? (
                      <>
                        <div
                          style={{
                            width: '14px',
                            height: '14px',
                            border: '2px solid #ffffff',
                            borderTopColor: 'transparent',
                            borderRadius: '50%',
                            animation: 'spin 0.6s linear infinite'
                          }}
                        />
                        Saving to Supabase...
                      </>
                    ) : (
                      'Publish Report'
                    )}
                  </button>
                </div>
              </form>
            )}
          </div>
        </div>
      )}

      {/* DELETE CONFIRMATION MODAL */}
      {itemToDelete && (
        <div className="modal-overlay" onClick={() => !deleting && setItemToDelete(null)}>
          <div
            className="modal-content-card"
            onClick={(e) => e.stopPropagation()}
            style={{ maxWidth: '420px', textAlign: 'center' }}
          >
            <div
              style={{
                width: '48px',
                height: '48px',
                borderRadius: '50%',
                background: '#fee2e2',
                color: '#dc2626',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                margin: '0 auto 1rem auto'
              }}
            >
              <Trash2 size={24} />
            </div>

            <h3 style={{ fontSize: '1.15rem', fontWeight: '800', color: '#0f172a' }}>
              Delete Complaint?
            </h3>
            <p style={{ fontSize: '0.82rem', color: '#64748b', marginTop: '0.4rem', lineHeight: '1.4' }}>
              Are you sure you want to permanently delete{' '}
              <strong>"{itemToDelete.title}"</strong>?
              <br />
              This will remove the database record and delete any uploaded photo from Supabase Storage.
            </p>

            <div style={{ display: 'flex', justifyContent: 'center', gap: '0.75rem', marginTop: '1.5rem' }}>
              <button
                type="button"
                disabled={deleting}
                onClick={() => setItemToDelete(null)}
                style={{
                  padding: '0.5rem 1.1rem',
                  background: '#f1f5f9',
                  border: '1px solid #cbd5e1',
                  borderRadius: '6px',
                  fontWeight: '700',
                  fontSize: '0.82rem',
                  cursor: 'pointer'
                }}
              >
                Cancel
              </button>

              <button
                type="button"
                disabled={deleting}
                onClick={confirmDelete}
                style={{
                  padding: '0.5rem 1.3rem',
                  background: '#dc2626',
                  color: '#ffffff',
                  border: 'none',
                  borderRadius: '6px',
                  fontWeight: '800',
                  fontSize: '0.82rem',
                  cursor: deleting ? 'not-allowed' : 'pointer',
                  display: 'flex',
                  alignItems: 'center',
                  gap: '0.3rem'
                }}
              >
                {deleting ? 'Deleting...' : 'Yes, Delete Report'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* LIGHTBOX MODAL */}
      {lightboxImage && (
        <div className="lf-lightbox-overlay" onClick={() => setLightboxImage(null)}>
          <div className="lf-lightbox-content" onClick={(e) => e.stopPropagation()}>
            <img src={lightboxImage} alt="Enlarged view" className="lf-lightbox-img" />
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
    </section>
  );
};
