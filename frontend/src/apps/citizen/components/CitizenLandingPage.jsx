import React, { useState } from 'react';
import {
  ShieldAlert,
  Waves,
  Store,
  Home as HomeIcon,
  MapPin,
  ArrowRight,
  AlertTriangle,
  FileText,
  Users,
  Compass,
  Maximize2,
  X,
  Building2,
  Zap,
  PhoneCall,
  Eye
} from 'lucide-react';
import { RiverTelemetryWidget } from '../../../components/RiverTelemetryWidget';

export const CitizenLandingPage = ({
  onLaunchPortal,
  onSelectTaluka,
  selectedTaluka,
  talukas = [],
  allTalukaData = {},
  onOpenAuth,
  onOpenSOS
}) => {
  // Lightbox modal state for viewing newspaper or flood photos
  const [lightboxImage, setLightboxImage] = useState(null);

  const newsItems = [
    {
      id: 'newspaper',
      type: 'Official Newspaper Report',
      source: 'ANI / State Disaster Archive',
      headline: 'RAIN INTENSITY COMES DOWN IN EPICENTRE — ARMY AT CHIPLUN',
      subheadline: 'District-wise casualties of floods and landslides recorded across Konkan & Western Maharashtra',
      image: '/disaster_news/newspaper_epicenter_chiplun.png',
      caption: 'Original Front-page Coverage: Army, Navy, Air Force, NDRF & SDRF deployed for unprecedented rescue operations across Chiplun and coastal Ratnagiri.',
      stats: [
        { label: 'Persons Evacuated Statewide', value: '2,29,074' },
        { label: 'Ratnagiri Rivers in Spate', value: '8 Rivers (Vashishti, Jagbudi, etc.)' },
        { label: 'Mahabaleshwar Catchment Rain', value: '594 mm / 24 hrs' }
      ]
    },
    {
      id: 'depot',
      type: 'On-Ground Evidence',
      source: 'Chiplun Disaster Log',
      headline: 'Chiplun ST Bus Depot & Transport Grid Completely Submerged',
      subheadline: 'Water levels surged over 20+ feet within hours, paralyzing connectivity and emergency transit.',
      image: '/disaster_news/chiplun_flood_buses_submerged.png',
      caption: 'State Transport (ST) buses and municipal transit submerged in muddy flash-flood waters from the Vashishti river overflow.',
      stats: [
        { label: 'Peak Flood Level', value: '18 - 22 ft' },
        { label: 'Public Transit Disruption', value: '100% in Low-lying Zones' }
      ]
    },
    {
      id: 'market',
      type: 'Commercial Area Impact',
      source: 'Ratnagiri Chamber of Commerce',
      headline: 'Commercial Markets Submerged: Shopkeepers Incur Massive Losses',
      subheadline: 'Vehicles floating and store inventories destroyed as flash floods hit Chiplun Bazar Peth.',
      image: '/disaster_news/chiplun_market_submerged_cars.png',
      caption: 'Ground-floor shops and cars submerged under 12 to 15 feet of water. Heavy losses reported in retail, electronics, and grain inventory.',
      stats: [
        { label: 'Commercial Units Inundated', value: '1,500+ Shops' },
        { label: 'Inventory Loss Ratio', value: 'Severe / Catastrophic' }
      ]
    },
    {
      id: 'bbc',
      type: 'Media Broadcast',
      source: 'BBC News Marathi',
      headline: 'चिपळूणच्या पुराची भीषण, थरारक दृश्यं...',
      subheadline: 'Live investigative reportage on Konkan coastal deluge and vulnerability of river-basin settlements.',
      image: '/disaster_news/bbc_marathi_chiplun_flood.png',
      caption: 'BBC News Marathi special broadcast detailing the harrowing conditions faced by residents and businesses during the Chiplun floods.',
      stats: [
        { label: 'Coverage Reach', value: 'Statewide Live Alert' },
        { label: 'Key Cause', value: 'High Tide + Torrential Ghat Runoff' }
      ]
    }
  ];

  const riverList = [
    { name: 'Vashishti River', taluka: 'Chiplun', risk: 'High Catchment Surge' },
    { name: 'Jagbudi River', taluka: 'Khed', risk: 'Rapid Overflow Level' },
    { name: 'Kajli River', taluka: 'Ratnagiri', risk: 'Tidal Backwater Impact' },
    { name: 'Kodvali River', taluka: 'Ratnagiri / Sangameshwar', risk: 'Flash Inundation' },
    { name: 'Shastri River', taluka: 'Sangameshwar', risk: 'Ghat Runoff Swell' },
    { name: 'Sonvi River', taluka: 'Sangameshwar', risk: 'Riverbank Inundation' },
    { name: 'Muchkundi River', taluka: 'Lanja / Rajapur', risk: 'Fast Current Rise' },
    { name: 'Bav River', taluka: 'Ratnagiri', risk: 'Estuary Convergence' }
  ];

  return (
    <div className="citizen-landing-page">
      {/* HERO SECTION */}
      <section className="landing-hero" id="home">
        <div className="landing-hero-bg-overlay" />
        <div className="landing-hero-content">
          {/* Top Slogan Badge */}
          <div className="hero-badge-container">
            <span className="hero-pill-badge pulse">
              <span className="pulse-dot" />
              रत्नागिरीचे रक्षक • OFFICIAL CITIZEN SAFETY NETWORK
            </span>
            <span className="hero-pill-badge secondary">
              <MapPin size={13} />
              Ratnagiri District, Maharashtra
            </span>
          </div>

          {/* App Name */}
          <h1 className="hero-app-title">
            <span className="highlight-text">SAHAAY</span>
            <span className="sub-app-title">सहकार्य आणि संरक्षण</span>
          </h1>

          {/* Short Slogan for Ratnagiri District */}
          <div className="hero-slogan-box">
            <h2 className="hero-slogan-main">
              Guarding Ratnagiri: Real-Time AI Flood & Landslide Defense for Coastal Maharashtra
            </h2>
            <p className="hero-slogan-marathi">
              "रत्नागिरी जिल्ह्यातील ९ तालुक्यांमधील पूर व भूस्खलनाच्या संकटावर मात करण्यासाठी — तंत्रज्ञान आणि नागरिकांचे अभेद्य सुरक्षा कवच."
            </p>
            <p className="hero-slogan-sub">
              Empowering <strong>Residents</strong> and <strong>Shopkeepers</strong> across Chiplun, Khed,
              Ratnagiri, and coastal Konkan with multi-hour advance predictive warnings, safe evacuation routes,
              and live river level telemetry before disaster strikes.
            </p>
          </div>

          {/* Key Metric Highlights */}
          <div className="hero-stats-strip">
            <div className="hero-stat-card">
              <span className="stat-number">9</span>
              <span className="stat-label">Talukas Monitored Live</span>
            </div>
            <div className="hero-stat-card">
              <span className="stat-number">8</span>
              <span className="stat-label">Vulnerable Konkan Rivers</span>
            </div>
            <div className="hero-stat-card">
              <span className="stat-number">4 - 6 hrs</span>
              <span className="stat-label">Advance Surge Warning</span>
            </div>
            <div className="hero-stat-card">
              <span className="stat-number">0</span>
              <span className="stat-label">Casualty Mission Target</span>
            </div>
          </div>

          {/* Action CTAs */}
          <div className="hero-actions">
            <button
              className="landing-btn-primary"
              onClick={() => onLaunchPortal('map')}
            >
              <span>Launch Live Safety Portal & Map</span>
              <ArrowRight size={18} />
            </button>

            <a href="#disaster-news" className="landing-btn-secondary">
              <FileText size={18} />
              <span>Review Ratnagiri Flood News & Photos</span>
            </a>

            <button
              className="landing-btn-outline"
              onClick={() => onOpenAuth('signup')}
            >
              <Users size={18} />
              <span>Register for Early Alerts</span>
            </button>
          </div>
        </div>
      </section>

      {/* QUICK LIVE TALUKA STATUS BAR */}
      <section className="landing-taluka-quickbar">
        <div className="landing-container">
          <div className="quickbar-header">
            <div className="quickbar-title">
              <Compass size={18} className="spin-slow" />
              <span>Ratnagiri District 9 Talukas — Current Risk Status</span>
            </div>
            <span className="quickbar-meta">Live AI Forecast & IMD Sensor Feed</span>
          </div>

          <div className="quickbar-chips">
            {talukas.map((t) => {
              const data = allTalukaData[t.name];
              const riskLevel = data?.risk?.risk_level || 'Low';
              const rain = data?.weather?.current?.rainfall_24h || 0;

              return (
                <button
                  key={t.name}
                  className={`taluka-chip ${riskLevel.toLowerCase()} ${selectedTaluka === t.name ? 'active' : ''}`}
                  onClick={() => {
                    onSelectTaluka(t.name);
                    onLaunchPortal('map');
                  }}
                  title={`Click to view live flood map for ${t.name}`}
                >
                  <span className="taluka-chip-name">📍 {t.name}</span>
                  <span className="taluka-chip-badge">{riskLevel.toUpperCase()}</span>
                  <span className="taluka-chip-rain">{rain} mm</span>
                </button>
              );
            })}
          </div>
        </div>
      </section>

      {/* SECTION 2: RATNAGIRI DISTRICT FLOOD & LANDSLIDE NEWS & GROUND REALITY */}
      <section className="landing-section news-section" id="disaster-news">
        <div className="landing-container">
          <div className="section-header-badge">
            <AlertTriangle size={15} />
            <span>GROUND REALITY & MEDIA REPORTS</span>
          </div>
          <h2 className="section-title">
            Ratnagiri District Floods & Landslides: When Waters Rise in Konkan
          </h2>
          <p className="section-description">
            The historical record from Chiplun, Khed, Mahad, and the Vashishti River basin demonstrates why reactive
            rescue is not enough. Without multi-hour predictive warnings, shopkeepers lose entire warehouses within
            minutes, and families are trapped on rooftops.
          </p>

          {/* Featured Newspaper Clipping Card (User-Supplied Photo) */}
          <div className="newspaper-featured-card">
            <div className="newspaper-card-grid">
              <div
                className="newspaper-image-wrapper"
                onClick={() => setLightboxImage(newsItems[0].image)}
                title="Click to view high-resolution newspaper clipping"
              >
                <img
                  src={newsItems[0].image}
                  alt="Rain intensity comes down in epicentre - Chiplun Army rescue newspaper"
                  className="newspaper-main-img"
                />
                <div className="image-zoom-hint">
                  <Maximize2 size={16} />
                  <span>Click to Expand Clipping</span>
                </div>
              </div>

              <div className="newspaper-details">
                <div className="newspaper-meta-tag">
                  <span className="newspaper-tag-label">{newsItems[0].type}</span>
                  <span className="newspaper-tag-source">{newsItems[0].source}</span>
                </div>

                <h3 className="newspaper-headline">{newsItems[0].headline}</h3>
                <p className="newspaper-subheadline">{newsItems[0].subheadline}</p>

                <p className="newspaper-summary-text">
                  Incessant heavy cloudbursts in Mahabaleshwar and the Western Ghats catchment (recording an unprecedented
                  <strong> 594 mm in 24 hours</strong>) unleashed thousands of cusecs of water down the Vashishti and
                  Jagbudi rivers. Army personnel, NDRF columns, SDRF, and Navy dive teams had to be deployed on war footing
                  as entire neighborhoods became inundated.
                </p>

                {/* Key Statistics pulled directly from the newspaper clipping */}
                <div className="newspaper-stats-grid">
                  <div className="newspaper-stat-item">
                    <span className="stat-val">2,29,074</span>
                    <span className="stat-desc">Total Citizens Evacuated across the state</span>
                  </div>
                  <div className="newspaper-stat-item">
                    <span className="stat-val">8 Rivers</span>
                    <span className="stat-desc">In Spate in Ratnagiri District</span>
                  </div>
                  <div className="newspaper-stat-item">
                    <span className="stat-val">594 mm</span>
                    <span className="stat-desc">Mahabaleshwar Catchment Record Rainfall</span>
                  </div>
                </div>

                <div className="newspaper-rivers-callout">
                  <strong>⚠️ Critical Rivers Over Danger Mark:</strong>
                  <span> Vashishti, Jagbudi, Kajli, Kodvali, Shastri, Sonvi, Muchkundi, Bav.</span>
                </div>
              </div>
            </div>
          </div>

          {/* Photo Journalism Grid: Chiplun Submerged Bus Depot, Market, and BBC Marathi Report */}
          <div className="ground-photos-grid">
            {newsItems.slice(1).map((item) => (
              <div
                key={item.id}
                className="photo-card"
                onClick={() => setLightboxImage(item.image)}
              >
                <div className="photo-thumbnail-wrap">
                  <img src={item.image} alt={item.headline} className="photo-thumbnail" />
                  <div className="photo-zoom-overlay">
                    <Eye size={18} />
                    <span>Enlarge Image</span>
                  </div>
                </div>
                <div className="photo-card-body">
                  <div className="photo-source-badge">{item.source}</div>
                  <h4 className="photo-title">{item.headline}</h4>
                  <p className="photo-caption">{item.caption}</p>
                  <div className="photo-stat-row">
                    {item.stats.map((s, idx) => (
                      <div key={idx} className="photo-stat">
                        <strong>{s.value}</strong>
                        <span>{s.label}</span>
                      </div>
                    ))}
                  </div>
                </div>
              </div>
            ))}
          </div>

          {/* ECMWF GloFAS Live River Water Level & Flood Telemetry */}
          <div style={{ marginTop: '2rem' }}>
            <RiverTelemetryWidget
              taluka={selectedTaluka || 'Chiplun'}
              lat={talukas.find(t => t.name === selectedTaluka)?.lat || 17.53}
              lon={talukas.find(t => t.name === selectedTaluka)?.long || 73.52}
            />
          </div>

          {/* 8 Rivers in Spate in Ratnagiri District Informative Strip */}
          <div className="ratnagiri-rivers-strip">
            <h4 className="rivers-strip-title">
              <Waves size={18} />
              <span>The Major Lifelines & Flood Basins of Ratnagiri Monitored via GloFAS:</span>
            </h4>
            <div className="rivers-strip-tags">
              {riverList.map((r) => (
                <div
                  key={r.name}
                  className={`river-tag ${selectedTaluka.toLowerCase() === r.taluka.toLowerCase() ? 'active' : ''}`}
                  onClick={() => onSelectTaluka(r.taluka.split(' ')[0])}
                  style={{ cursor: 'pointer' }}
                  title="Click to switch live telemetry to this river basin"
                >
                  <strong>{r.name}</strong>
                  <span className="river-taluka">({r.taluka})</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* SECTION 3: HOW SAHAAY PREVENTS CATASTROPHIC DISASTER FOR SHOPKEEPERS & RESIDENTS */}
      <section className="landing-section solution-section" id="solution">
        <div className="landing-container">
          {/* THE CORE USER REQUIREMENT BANNER */}
          <div className="avoid-disaster-banner">
            <div className="avoid-banner-badge">
              <ShieldAlert size={22} />
              <span>CRITICAL DEFENSE MISSION</span>
            </div>
            <h2 className="avoid-banner-title">
              To Avoid This Type of Catastrophic Disaster, SAHAAY is Built for Shopkeepers & Residents
            </h2>
            <p className="avoid-banner-marathi">
              "अशा प्रकारच्या भीषण पुराच्या आपत्तीपासून व्यापारी (Shopkeepers) आणि स्थानिक रहिवाशांचे (Residents)
              कोट्यवधींचे नुकसान व जीवितहानी टाळण्यासाठी — 'सहाय' एक संजीवनी ठरते!"
            </p>
            <p className="avoid-banner-sub">
              The 2021 Chiplun deluge caused hundreds of crores of commercial stock destruction in Bazar Peth
              and displaced thousands of families with zero advance warning. SAHAAY eliminates this vulnerability
              with predictive hydro-meteorological AI, actionable SMS/WhatsApp bulletins, and automated emergency routing.
            </p>
          </div>

          {/* DUAL COMPARATIVE SOLUTION GRIDS: SHOPKEEPERS vs RESIDENTS */}
          <div className="solutions-grid">
            {/* CARD 1: FOR SHOPKEEPERS & MERCHANTS */}
            <div className="solution-card shopkeeper-card">
              <div className="solution-card-header">
                <div className="solution-icon-wrap shopkeeper-icon">
                  <Store size={26} />
                </div>
                <div>
                  <span className="solution-role-tag">COMMERCIAL & BUSINESS DEFENSE</span>
                  <h3 className="solution-card-title">How SAHAAY Helps Shopkeepers</h3>
                </div>
              </div>

              <p className="solution-intro">
                Protects inventory, electrical machinery, raw materials, and retail goods in vulnerable low-lying
                market centers like Chiplun Bazar Peth, Khed market, and coastal bazaars:
              </p>

              <div className="solution-features-list">
                <div className="solution-feature-item">
                  <div className="feature-bullet check-shop">✓</div>
                  <div>
                    <strong>4 - 6 Hours Early Inventory Relocation Warning</strong>
                    <p>
                      Receive high-confidence flood surge probability alerts hours before river water breaches street
                      level, allowing safe transport of electronics, cloth, grains, and documents to upper floors.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-shop">✓</div>
                  <div>
                    <strong>Upstream Catchment & Dam Discharge Telemetry</strong>
                    <p>
                      Tracks real-time rainfall runoff in Mahabaleshwar and Koyna catchments feeding directly into the
                      Vashishti basin, warning of sudden surge waves well in advance.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-shop">✓</div>
                  <div>
                    <strong>Geo-Verified Damage Photos for Rapid Insurance Claims</strong>
                    <p>
                      Built-in citizen camera submission module logs GPS and timestamped audit photos directly to the
                      District Authority for fast-tracked disaster relief and insurance verification.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-shop">✓</div>
                  <div>
                    <strong>Community Merchant Evacuation Coordination</strong>
                    <p>
                      Connects with local transport volunteers, truck owners, and warehouse hubs located above flood contour lines.
                    </p>
                  </div>
                </div>
              </div>

              <div className="solution-card-footer">
                <button
                  className="role-cta-btn shop-cta"
                  onClick={() => onOpenAuth('signup')}
                >
                  <Store size={16} />
                  <span>Register Shop for Flood Alerts</span>
                </button>
              </div>
            </div>

            {/* CARD 2: FOR RESIDENTIAL HOMES & FAMILIES */}
            <div className="solution-card resident-card">
              <div className="solution-card-header">
                <div className="solution-icon-wrap resident-icon">
                  <HomeIcon size={26} />
                </div>
                <div>
                  <span className="solution-role-tag">CIVILIAN & FAMILY SAFETY</span>
                  <h3 className="solution-card-title">How SAHAAY Helps Residents</h3>
                </div>
              </div>

              <p className="solution-intro">
                Safeguards households, elders, children, and livestock from flash floods, riverbank collapses, and
                Western Ghats landslides across all 9 Talukas of Ratnagiri:
              </p>

              <div className="solution-features-list">
                <div className="solution-feature-item">
                  <div className="feature-bullet check-res">✓</div>
                  <div>
                    <strong>Instant Taluka Risk Assessment (Safe / Moderate / Critical)</strong>
                    <p>
                      Color-coded danger indicators powered by Random Forest ML models trained on Konkan historical rainfall
                      and topography.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-res">✓</div>
                  <div>
                    <strong>Automatic Route Guidance to Designated Shelters</strong>
                    <p>
                      GPS calculation identifies the closest high-ground schools, community centers, and temples with
                      live capacity and contact details.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-res">✓</div>
                  <div>
                    <strong>1-Touch Emergency SOS Dispatch</strong>
                    <p>
                      Instantly transmits distress alerts and exact coordinates to the District Emergency Operations
                      Center (EOC), NDRF, and SDRF rescue squads.
                    </p>
                  </div>
                </div>

                <div className="solution-feature-item">
                  <div className="feature-bullet check-res">✓</div>
                  <div>
                    <strong>Nearby Family Reunion & Lost-and-Found Network</strong>
                    <p>
                      A localized community registry to verify the safety of separated family members, children, and pets
                      during chaotic flood evacuations.
                    </p>
                  </div>
                </div>
              </div>

              <div className="solution-card-footer">
                <button
                  className="role-cta-btn res-cta"
                  onClick={() => onLaunchPortal('map')}
                >
                  <Compass size={16} />
                  <span>Find Nearest Safe Shelter Now</span>
                </button>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* SECTION 4: ABOUT US SECTION */}
      <section className="landing-section about-section" id="about-us">
        <div className="landing-container">
          <div className="section-header-badge">
            <Building2 size={15} />
            <span>ABOUT SAHAAY</span>
          </div>
          <h2 className="section-title">Built for the Unique Geography of Ratnagiri District</h2>
          <p className="section-description">
            Ratnagiri is not like any other district. Sandwiched between the towering Western Ghats (Sahyadri) and
            the Arabian Sea, rain clouds drop massive volumes of water within hours. Fast-flowing mountain rivers
            meet tidal backwaters, creating extreme flood bottlenecks.
          </p>

          <div className="about-grid">
            <div className="about-card">
              <div className="about-icon-badge">
                <Zap size={22} />
              </div>
              <h4>Machine Learning Early Warning</h4>
              <p>
                Our core prediction engine analyzes 7-day cumulative rainfall lags, evaporation rates, and humidity
                patterns to identify catastrophic flood risk hours before rivers overflow.
              </p>
            </div>

            <div className="about-card">
              <div className="about-icon-badge">
                <ShieldAlert size={22} />
              </div>
              <h4>Authority & Citizen Synchronization</h4>
              <p>
                SAHAAY bridges the gap between the District EOC command center and ground citizens. Alerts verified
                by authorities are instantly pushed to citizens' dashboards.
              </p>
            </div>

            <div className="about-card">
              <div className="about-icon-badge">
                <Users size={22} />
              </div>
              <h4>Hyper-Localized to 9 Talukas</h4>
              <p>
                From Chiplun's river basin to Guhagar's coast and Mandangad's mountain roads, every taluka has its own
                calibrated model thresholds and designated rescue shelters.
              </p>
            </div>
          </div>

          <div className="about-banner-strip">
            <div className="about-strip-text">
              <strong>Need Immediate Emergency Assistance in Ratnagiri?</strong>
              <span>Our emergency dispatch protocol connects directly to District Control Room & NDRF.</span>
            </div>
            <button className="about-sos-btn" onClick={onOpenSOS}>
              <PhoneCall size={16} />
              <span>Call Emergency SOS (112 / 1077)</span>
            </button>
          </div>
        </div>
      </section>

      {/* LIGHTBOX MODAL FOR ZOOMING NEWSPAPER OR GROUND PHOTOS */}
      {lightboxImage && (
        <div className="lightbox-overlay" onClick={() => setLightboxImage(null)}>
          <div className="lightbox-content" onClick={(e) => e.stopPropagation()}>
            <button
              className="lightbox-close-btn"
              onClick={() => setLightboxImage(null)}
              aria-label="Close photo preview"
            >
              <X size={24} />
            </button>
            <img src={lightboxImage} alt="Enlarged disaster coverage" className="lightbox-image" />
          </div>
        </div>
      )}
    </div>
  );
};
