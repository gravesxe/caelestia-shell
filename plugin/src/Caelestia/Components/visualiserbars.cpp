#include "visualiserbars.hpp"

#include <qquickwindow.h>
#include <qsggeometry.h>
#include <qsgnode.h>
#include <qsgvertexcolormaterial.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <numbers>

namespace {

constexpr qreal k_frameTime = 1.0 / 60.0;

constexpr int k_cornerSegments = 6;
// Outline of a bar from bottom left to bottom right, going over both top corners
constexpr int k_outlinePoints = 2 * (k_cornerSegments + 1) + 2;
// A solid inner outline, plus a transparent outer one to feather the edges
constexpr int k_barVertices = k_outlinePoints * 2;
constexpr int k_barIndices = (k_outlinePoints - 2) * 3 + (k_outlinePoints - 1) * 6;
constexpr int k_maxBars = 65535 / k_barVertices; // Indices are 16 bit

using Vertex = QSGGeometry::ColoredPoint2D;

struct Gradient {
    QColor top;
    QColor bottom;
    qreal y;
    qreal height;

    void setVertex(Vertex& vertex, const QPointF& pos, bool transparent) const {
        if (transparent) {
            vertex.set(static_cast<float>(pos.x()), static_cast<float>(pos.y()), 0, 0, 0, 0);
            return;
        }

        const auto t = static_cast<float>(std::clamp((pos.y() - y) / height, 0.0, 1.0));
        const float alpha = std::lerp(top.alphaF(), bottom.alphaF(), t);
        const auto channel = [t, alpha](float from, float to) {
            return static_cast<uchar>(std::lround(std::lerp(from, to, t) * alpha * 255.0f)); // Premultiplied
        };
        vertex.set(static_cast<float>(pos.x()), static_cast<float>(pos.y()), channel(top.redF(), bottom.redF()),
            channel(top.greenF(), bottom.greenF()), channel(top.blueF(), bottom.blueF()),
            static_cast<uchar>(std::lround(alpha * 255.0f)));
    }
};

// Unit circle points from the left to the top
const std::array<QPointF, k_cornerSegments + 1>& cornerPoints() {
    static const auto s_points = [] {
        std::array<QPointF, k_cornerSegments + 1> points;
        for (size_t i = 0; i < points.size(); ++i) {
            const qreal angle = static_cast<qreal>(i) / k_cornerSegments * std::numbers::pi / 2.0;
            points[i] = { std::cos(angle), std::sin(angle) };
        }
        return points;
    }();
    return s_points;
}

void writeOutline(Vertex* out, const QRectF& rect, qreal radius, const Gradient& gradient, bool transparent) {
    const auto& corner = cornerPoints();
    const auto put = [&](qreal x, qreal y) {
        gradient.setVertex(*out++, { x, std::min(y, rect.bottom()) }, transparent);
    };

    put(rect.left(), rect.bottom());
    for (const auto& p : corner)
        put(rect.left() + radius * (1.0 - p.x()), rect.top() + radius * (1.0 - p.y()));
    for (auto it = corner.rbegin(); it != corner.rend(); ++it)
        put(rect.right() - radius * (1.0 - it->x()), rect.top() + radius * (1.0 - it->y()));
    put(rect.right(), rect.bottom());
}

void writeIndices(quint16* out, int bars) {
    for (int bar = 0; bar < bars; ++bar) {
        const int inner = bar * k_barVertices;
        const int outer = inner + k_outlinePoints;
        const auto triangle = [&out](int a, int b, int c) {
            *out++ = static_cast<quint16>(a);
            *out++ = static_cast<quint16>(b);
            *out++ = static_cast<quint16>(c);
        };

        for (int i = 1; i < k_outlinePoints - 1; ++i)
            triangle(inner, inner + i, inner + i + 1);
        for (int i = 0; i < k_outlinePoints - 1; ++i) {
            triangle(inner + i, outer + i, outer + i + 1);
            triangle(inner + i, outer + i + 1, inner + i + 1);
        }
    }
}

} // namespace

namespace caelestia::shell::components {

VisualiserBars::VisualiserBars(QQuickItem* parent)
    : QQuickItem(parent) {
    setFlag(ItemHasContents);
}

void VisualiserBars::advance(qreal dt) {
    if (m_displayValues.isEmpty() || m_settled)
        return;

    // Skip display frames to stay at the rate nearest to 60fps that divides the refresh rate
    m_pendingTime += dt;
    if (m_pendingTime < k_frameTime - dt / 2.0)
        return;

    // Time is in seconds (from FrameAnimation.frameTime), convert to ms
    const qreal dtMs = m_pendingTime * 1000.0;
    m_pendingTime = 0.0;
    const qreal tau = m_animationDuration / 3.0;
    const qreal alpha = 1.0 - std::exp(-dtMs / tau);

    bool allSettled = true;

    for (qsizetype i = 0; i < m_displayValues.size(); ++i) {
        const double diff = m_targetValues[i] - m_displayValues[i];

        if (std::abs(diff) > 0.001) {
            m_displayValues[i] += diff * alpha;
            allSettled = false;
        } else {
            m_displayValues[i] = m_targetValues[i];
        }
    }

    update();

    if (allSettled && !m_settled) {
        m_settled = true;
        emit settledChanged();
    }
}

void VisualiserBars::geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry) {
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.size() != oldGeometry.size())
        update();
}

QSGNode* VisualiserBars::updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData*) {
    const qreal w = width();
    const qreal h = height();
    const auto count = static_cast<int>(std::min<qsizetype>(m_displayValues.size(), k_maxBars / 2));
    const qreal sideWidth = w * (1.0 - m_centerGap) / 2.0;
    const qreal slotWidth = count > 0 ? sideWidth / count : 0.0;
    const qreal barWidth = slotWidth - m_spacing;
    const qreal maxBarHeight = h * 0.4;

    if (barWidth <= 0 || maxBarHeight <= 0) {
        delete oldNode;
        return nullptr;
    }

    auto* node = static_cast<QSGGeometryNode*>(oldNode);
    if (!node) {
        node = new QSGGeometryNode;
        auto* const geometry = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0, 0);
        geometry->setDrawingMode(QSGGeometry::DrawTriangles);
        geometry->setVertexDataPattern(QSGGeometry::StreamPattern);
        node->setGeometry(geometry);
        node->setMaterial(new QSGVertexColorMaterial);
        node->setFlags(QSGNode::OwnsGeometry | QSGNode::OwnsMaterial);
    }

    auto* const geometry = node->geometry();
    const int bars = count * 2;
    if (geometry->vertexCount() != bars * k_barVertices) {
        geometry->allocate(bars * k_barVertices, bars * k_barIndices);
        writeIndices(geometry->indexDataAsUShort(), bars);
    }

    const Gradient gradient{ m_primaryColor.toRgb(), m_secondaryColor.toRgb(), h - maxBarHeight, maxBarHeight };
    const qreal feather = 0.5 / (window() ? window()->effectiveDevicePixelRatio() : 1.0);
    auto* vertices = geometry->vertexDataAsColoredPoint2D();

    for (int bar = 0; bar < bars; ++bar, vertices += k_barVertices) {
        const bool rightSide = bar >= count;
        const int slot = rightSide ? bar - count : bar;
        const double value = std::clamp(m_displayValues[rightSide ? slot : count - slot - 1], 0.0, 1.0);
        const qreal barHeight = value * maxBarHeight;

        if (barHeight <= 0) {
            std::fill_n(vertices, k_barVertices, Vertex{});
            continue;
        }

        const QRectF rect(slot * slotWidth + (rightSide ? w - sideWidth : 0), h - barHeight, barWidth, barHeight);
        const qreal radius = std::max(0.0, std::min({ m_rounding, barWidth / 2.0, barHeight }));
        const qreal inset = std::min(feather, barWidth / 2.0);

        // The bottom edge stays put as it sits on the edge of the item
        writeOutline(vertices, rect.adjusted(inset, std::min(inset, barHeight), -inset, 0),
            std::max(0.0, radius - inset), gradient, false);
        writeOutline(vertices + k_outlinePoints, rect.adjusted(-feather, -feather, feather, 0), radius + feather,
            gradient, true);
    }

    node->markDirty(QSGNode::DirtyGeometry);
    return node;
}

QVector<double> VisualiserBars::values() const {
    return m_targetValues;
}

void VisualiserBars::setValues(const QVector<double>& values) {
    m_targetValues = values;

    if (m_displayValues.size() != values.size())
        m_displayValues.resize(values.size(), 0.0);

    if (m_settled) {
        m_settled = false;
        emit settledChanged();
    }

    emit valuesChanged();
}

bool VisualiserBars::settled() const {
    return m_settled;
}

QColor VisualiserBars::primaryColor() const {
    return m_primaryColor;
}

void VisualiserBars::setPrimaryColor(const QColor& color) {
    if (m_primaryColor == color)
        return;

    m_primaryColor = color;
    emit primaryColorChanged();
    update();
}

QColor VisualiserBars::secondaryColor() const {
    return m_secondaryColor;
}

void VisualiserBars::setSecondaryColor(const QColor& color) {
    if (m_secondaryColor == color)
        return;

    m_secondaryColor = color;
    emit secondaryColorChanged();
    update();
}

qreal VisualiserBars::rounding() const {
    return m_rounding;
}

void VisualiserBars::setRounding(qreal rounding) {
    if (qFuzzyCompare(m_rounding + 1.0, rounding + 1.0))
        return;

    m_rounding = rounding;
    emit roundingChanged();
    update();
}

qreal VisualiserBars::spacing() const {
    return m_spacing;
}

void VisualiserBars::setSpacing(qreal spacing) {
    if (qFuzzyCompare(m_spacing + 1.0, spacing + 1.0))
        return;

    m_spacing = spacing;
    emit spacingChanged();
    update();
}

qreal VisualiserBars::centerGap() const {
    return m_centerGap;
}

void VisualiserBars::setCenterGap(qreal centerGap) {
    if (qFuzzyCompare(m_centerGap + 1.0, centerGap + 1.0))
        return;

    m_centerGap = centerGap;
    emit centerGapChanged();
    update();
}

int VisualiserBars::animationDuration() const {
    return m_animationDuration;
}

void VisualiserBars::setAnimationDuration(int duration) {
    if (m_animationDuration == duration)
        return;

    m_animationDuration = duration;
    emit animationDurationChanged();
}

} // namespace caelestia::shell::components
